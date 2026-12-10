/* HMCR-1192: Match hard surfacing blackout audiences by assigned role. */
SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    DECLARE @ContractorRoleName VARCHAR(30);
    SELECT TOP (1) @ContractorRoleName = [NAME]
    FROM [dbo].[HMR_ROLE]
    WHERE [NAME] IN ('5 Maintenance Contractor', 'Maintenance Contractor', 'MAINT_CONTRACTOR')
      AND [IS_INTERNAL] = 0
      AND ([END_DATE] IS NULL OR [END_DATE] > GETUTCDATE())
    ORDER BY CASE [NAME]
        WHEN '5 Maintenance Contractor' THEN 1
        WHEN 'Maintenance Contractor' THEN 2
        ELSE 3
    END;

    IF @ContractorRoleName IS NULL
        THROW 50003, 'Active maintenance contractor role not found.', 1;

    -- Keep the legacy audience during rollout so the running API remains protected.
    -- The new API ignores USER_TYPE audiences and matches this ROLE audience.
    DECLARE @MigrationTimestamp DATETIME = GETUTCDATE();
    DECLARE @MigrationUserId VARCHAR(30) = LEFT(COALESCE(CONVERT(VARCHAR(128), SUSER_SNAME()), USER_NAME(), 'MIGRATION'), 30);
    DECLARE @MigrationUserGuid UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000000';

    INSERT INTO [dbo].[HMR_SUBMISSION_CONFIG_AUDIENCE]
    (
        [SUBMISSION_CONFIGURATION_ID], [AUDIENCE_TYPE], [AUDIENCE_VALUE],
        [APP_CREATE_USERID], [APP_CREATE_TIMESTAMP], [APP_CREATE_USER_GUID], [APP_CREATE_USER_DIRECTORY],
        [APP_LAST_UPDATE_USERID], [APP_LAST_UPDATE_TIMESTAMP], [APP_LAST_UPDATE_USER_GUID], [APP_LAST_UPDATE_USER_DIRECTORY]
    )
    SELECT
        config.[SUBMISSION_CONFIGURATION_ID], 'ROLE', @ContractorRoleName,
        @MigrationUserId, @MigrationTimestamp, @MigrationUserGuid, 'DATABASE',
        @MigrationUserId, @MigrationTimestamp, @MigrationUserGuid, 'DATABASE'
    FROM [dbo].[HMR_SUBMISSION_CONFIGURATION] config
    WHERE config.[CONFIGURATION_KEY] LIKE 'CAPITALIZED_HARD_SURFACING%'
      AND EXISTS
      (
          SELECT 1 FROM [dbo].[HMR_SUBMISSION_CONFIG_AUDIENCE] legacy
          WHERE legacy.[SUBMISSION_CONFIGURATION_ID] = config.[SUBMISSION_CONFIGURATION_ID]
            AND legacy.[AUDIENCE_TYPE] = 'USER_TYPE'
            AND legacy.[AUDIENCE_VALUE] = 'BUSINESS'
      )
      AND NOT EXISTS
      (
          SELECT 1 FROM [dbo].[HMR_SUBMISSION_CONFIG_AUDIENCE] existing
          WHERE existing.[SUBMISSION_CONFIGURATION_ID] = config.[SUBMISSION_CONFIGURATION_ID]
            AND existing.[AUDIENCE_TYPE] = 'ROLE'
            AND existing.[AUDIENCE_VALUE] = @ContractorRoleName
      );

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
