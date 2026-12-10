/* HMCR-1192: Block asphalt paving and RAP at 450 tonnes, including equality. */
SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;

    IF EXISTS
    (
        SELECT 1
        FROM [dbo].[HMR_SUBMISSION_CONFIGURATION] configuration
        WHERE configuration.[CONFIGURATION_KEY] IN
        (
            'CAPITALIZED_HARD_SURFACING',
            'CAPITALIZED_HARD_SURFACING_DEV_TEST_20260922'
        )
        AND
        (
            SELECT COUNT(*)
            FROM [dbo].[HMR_SUBMISSION_CONFIG_RULE] rule
            WHERE rule.[SUBMISSION_CONFIGURATION_ID] = configuration.[SUBMISSION_CONFIGURATION_ID]
              AND rule.[RULE_TYPE] = 'ACTIVITY_ACCOMPLISHMENT'
              AND rule.[DISPLAY_ORDER] = 1
              AND rule.[DISPLAY_LABEL] = 'Asphalt paving activities'
              AND rule.[THRESHOLD_VALUE] = 450
              AND rule.[UNIT_OF_MEASURE] = 'tonne'
              AND rule.[COMPARISON_OPERATOR] IN ('GT', 'GTE')
        ) <> 1
    )
        THROW 50004, 'Expected one 450-tonne asphalt rule per hard surfacing configuration.', 1;

    DECLARE @MigrationTimestamp DATETIME = GETUTCDATE();
    DECLARE @MigrationUserId VARCHAR(30) = LEFT(COALESCE(CONVERT(VARCHAR(128), SUSER_SNAME()), USER_NAME(), 'MIGRATION'), 30);
    DECLARE @MigrationUserGuid UNIQUEIDENTIFIER = '00000000-0000-0000-0000-000000000000';

    UPDATE rule
    SET rule.[COMPARISON_OPERATOR] = 'GTE',
        rule.[CONCURRENCY_CONTROL_NUMBER] = rule.[CONCURRENCY_CONTROL_NUMBER] + 1,
        rule.[APP_LAST_UPDATE_USERID] = @MigrationUserId,
        rule.[APP_LAST_UPDATE_TIMESTAMP] = @MigrationTimestamp,
        rule.[APP_LAST_UPDATE_USER_GUID] = @MigrationUserGuid,
        rule.[APP_LAST_UPDATE_USER_DIRECTORY] = 'DATABASE'
    FROM [dbo].[HMR_SUBMISSION_CONFIG_RULE] rule
    INNER JOIN [dbo].[HMR_SUBMISSION_CONFIGURATION] configuration
        ON configuration.[SUBMISSION_CONFIGURATION_ID] = rule.[SUBMISSION_CONFIGURATION_ID]
    WHERE configuration.[CONFIGURATION_KEY] IN
    (
        'CAPITALIZED_HARD_SURFACING',
        'CAPITALIZED_HARD_SURFACING_DEV_TEST_20260922'
    )
      AND rule.[RULE_TYPE] = 'ACTIVITY_ACCOMPLISHMENT'
      AND rule.[DISPLAY_ORDER] = 1
      AND rule.[DISPLAY_LABEL] = 'Asphalt paving activities'
      AND rule.[THRESHOLD_VALUE] = 450
      AND rule.[UNIT_OF_MEASURE] = 'tonne'
      AND rule.[COMPARISON_OPERATOR] = 'GT';

    UPDATE [dbo].[HMR_SUBMISSION_STATUS]
    SET [LONG_DESCRIPTION] = 'Reason: Blackout Period Capitalization Threshold Met',
        [CONCURRENCY_CONTROL_NUMBER] = [CONCURRENCY_CONTROL_NUMBER] + 1,
        [APP_LAST_UPDATE_USERID] = @MigrationUserId,
        [APP_LAST_UPDATE_TIMESTAMP] = @MigrationTimestamp,
        [APP_LAST_UPDATE_USER_GUID] = @MigrationUserGuid,
        [APP_LAST_UPDATE_USER_DIRECTORY] = 'DATABASE'
    WHERE [STATUS_CODE] = 'SB'
      AND [LONG_DESCRIPTION] = 'Reason: Blackout Period Threshold Exceeded';

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
