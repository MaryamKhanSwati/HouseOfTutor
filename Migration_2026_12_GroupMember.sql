-- ============================================================================
-- Migration_2026_12_GroupMember.sql
-- Fees for make-up classes, double fee saved with the booking, complaints from
-- parents and the "make-up room changed" notification.
-- Run after Migration_2026_12_Features.sql. Safe to run more than once, deletes
-- no data. Take a backup first and select your database (USE HouseofTutorDb;).
-- ============================================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Fee multiplier agreed when the class was booked (2 = beyond the tutor's normal radius).
--    NULL = booked before this column existed; the fee is then worked out from the locations.
IF COL_LENGTH('dbo.Request', 'fee_multiplier') IS NULL
    ALTER TABLE dbo.Request ADD fee_multiplier DECIMAL(4,2) NULL;
GO

-- 2. Make-up class fees. session_price NULL = held before make-ups were charged, never billed.
IF COL_LENGTH('dbo.Makeup_Class', 'session_price') IS NULL
    ALTER TABLE dbo.Makeup_Class ADD session_price DECIMAL(10,2) NULL;
-- The one-to-one booking a single student's make-up belongs to (its course fee pays for it).
IF COL_LENGTH('dbo.Makeup_Class', 'request_group_id') IS NULL
    ALTER TABLE dbo.Makeup_Class ADD request_group_id INT NULL
        CONSTRAINT FK_Makeup_Class_Request_Group FOREIGN KEY REFERENCES dbo.Request_Group(request_group_id);
-- group_fee_id NULL = not billed yet.
IF COL_LENGTH('dbo.Makeup_Class_Student', 'group_fee_id') IS NULL
    ALTER TABLE dbo.Makeup_Class_Student ADD group_fee_id INT NULL;
GO

-- 3. A parent's complaint goes to the admin and is not against one person.
--    Constraints are found by what they check, because their names differ between databases.
IF COLUMNPROPERTY(OBJECT_ID(N'dbo.Complaint'), 'accused_user_id', 'AllowsNull') = 0
BEGIN
    DECLARE @drop NVARCHAR(MAX) = N'';
    SELECT @drop += N'DROP INDEX ' + QUOTENAME(i.name) + N' ON dbo.Complaint;'
    FROM sys.indexes i
    WHERE i.object_id = OBJECT_ID(N'dbo.Complaint') AND i.is_primary_key = 0 AND EXISTS (
        SELECT 1 FROM sys.index_columns ic JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
        WHERE ic.object_id = i.object_id AND ic.index_id = i.index_id AND c.name = 'accused_user_id');
    SELECT @drop += N'ALTER TABLE dbo.Complaint DROP CONSTRAINT ' + QUOTENAME(f.name) + N';'
    FROM sys.foreign_key_columns fc JOIN sys.foreign_keys f ON f.object_id = fc.constraint_object_id
    WHERE fc.parent_object_id = OBJECT_ID(N'dbo.Complaint')
      AND COL_NAME(fc.parent_object_id, fc.parent_column_id) = 'accused_user_id';
    SELECT @drop += N'ALTER TABLE dbo.Complaint DROP CONSTRAINT ' + QUOTENAME(name) + N';'
    FROM sys.check_constraints
    WHERE parent_object_id = OBJECT_ID(N'dbo.Complaint') AND definition LIKE '%accused_user_id%';

    BEGIN TRANSACTION;
    EXEC sp_executesql @drop;
    ALTER TABLE dbo.Complaint ALTER COLUMN accused_user_id INT NULL;
    ALTER TABLE dbo.Complaint WITH CHECK ADD
        CONSTRAINT CK_Complaint_NoSelfComplaint CHECK (complainant_user_id <> accused_user_id),
        CONSTRAINT FK_Complaint_Accused FOREIGN KEY (accused_user_id) REFERENCES dbo.Users(user_id);
    CREATE INDEX IX_Complaint_Accused_CreatedAt ON dbo.Complaint(accused_user_id, created_at DESC);
    CREATE INDEX IX_Complaint_DuplicateCheck
        ON dbo.Complaint(complainant_user_id, accused_user_id, related_request_id, created_at DESC);
    COMMIT TRANSACTION;
END;
GO
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE parent_object_id = OBJECT_ID(N'dbo.Complaint_Status_History')
                 AND definition LIKE '%changed_by_role%Parent%')
BEGIN
    DECLARE @role NVARCHAR(MAX) = N'';
    SELECT @role += N'ALTER TABLE dbo.Complaint_Status_History DROP CONSTRAINT ' + QUOTENAME(name) + N';'
    FROM sys.check_constraints
    WHERE parent_object_id = OBJECT_ID(N'dbo.Complaint_Status_History') AND definition LIKE '%changed_by_role%';
    BEGIN TRANSACTION;
    EXEC sp_executesql @role;
    ALTER TABLE dbo.Complaint_Status_History WITH CHECK ADD CONSTRAINT CK_ComplaintHistory_ActorRole
        CHECK (changed_by_role IN ('Student','Tutor','Admin','Parent'));
    COMMIT TRANSACTION;
END;
GO

-- 4. Notifications: keep every type that is allowed today and add the new one.
DECLARE @types NVARCHAR(MAX) = N'';
SELECT @types += N'ALTER TABLE dbo.Notification DROP CONSTRAINT ' + QUOTENAME(name)
    + N'; ALTER TABLE dbo.Notification WITH CHECK ADD CONSTRAINT ' + QUOTENAME(name)
    + N' CHECK (' + definition + N' OR notification_type = ''MakeupRoomChanged'');'
FROM sys.check_constraints
WHERE parent_object_id = OBJECT_ID(N'dbo.Notification') AND definition LIKE '%notification_type%'
  AND definition NOT LIKE '%MakeupRoomChanged%';
IF @types <> N''
BEGIN
    BEGIN TRANSACTION;
    EXEC sp_executesql @types;
    COMMIT TRANSACTION;
END;
GO
PRINT 'Migration_2026_12_GroupMember finished.';
