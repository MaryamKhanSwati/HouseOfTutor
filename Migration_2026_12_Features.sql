-- ============================================================================
-- Migration_2026_12_Features.sql
-- Individual attendance, student verification, LT room per student, announcements,
-- assessment question file, class leave, one-to-one make-ups and study group fees.
-- Additive and safe to run more than once. Take a backup first.
-- Select your database before running it (USE HouseofTutorDb;).
-- ============================================================================
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 0. Attendance --------------------------------------------------------------
IF OBJECT_ID(N'dbo.Individual_Class_Attendance', N'U') IS NULL
CREATE TABLE dbo.Individual_Class_Attendance
(
    individual_attendance_id INT IDENTITY(1,1) PRIMARY KEY,
    request_id INT NOT NULL,
    tutor_id INT NOT NULL,
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    class_date DATE NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    attendance_status VARCHAR(20) NOT NULL
        CONSTRAINT CK_Individual_Attendance_Status CHECK (attendance_status IN ('Present','Absent','Late','Excused')),
    verification_status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Individual_Attendance_Verification DEFAULT 'Pending'
        CONSTRAINT CK_Individual_Attendance_Verification CHECK (verification_status IN ('Pending','Accepted','Rejected')),
    rejection_reason NVARCHAR(500) NULL,
    remarks NVARCHAR(300) NULL,
    marked_by_tutor_id INT NOT NULL,
    submitted_date DATETIME2 NULL,
    verified_date DATETIME2 NULL,
    updated_date DATETIME2 NULL,
    CONSTRAINT UQ_Individual_Attendance_Request UNIQUE (request_id),
    CONSTRAINT FK_Individual_Attendance_Request FOREIGN KEY (request_id) REFERENCES dbo.Request(request_id),
    CONSTRAINT FK_Individual_Attendance_Tutor FOREIGN KEY (tutor_id) REFERENCES dbo.Tutor(tutor_id),
    CONSTRAINT FK_Individual_Attendance_Student FOREIGN KEY (student_id) REFERENCES dbo.Student(student_id),
    CONSTRAINT FK_Individual_Attendance_Course FOREIGN KEY (course_id) REFERENCES dbo.Course(course_id),
    CONSTRAINT CK_Individual_Attendance_Time CHECK (start_time < end_time)
);
GO
IF OBJECT_ID(N'dbo.Individual_Class_Topic', N'U') IS NULL
CREATE TABLE dbo.Individual_Class_Topic
(
    individual_class_topic_id INT IDENTITY(1,1) PRIMARY KEY,
    individual_attendance_id INT NOT NULL,
    topic_id INT NOT NULL,
    created_date DATETIME NULL DEFAULT GETDATE(),
    CONSTRAINT UQ_Individual_Class_Topic UNIQUE (individual_attendance_id, topic_id),
    CONSTRAINT FK_Individual_Topic_Attendance FOREIGN KEY (individual_attendance_id)
        REFERENCES dbo.Individual_Class_Attendance(individual_attendance_id) ON DELETE CASCADE,
    CONSTRAINT FK_Individual_Topic_Topic FOREIGN KEY (topic_id) REFERENCES dbo.Course_Topic(topic_id)
);
GO
-- Attendance saved before verification existed counts as accepted; new rows start as Pending.
IF COL_LENGTH('dbo.Group_Class_Attendance', 'verification_status') IS NULL
BEGIN
    ALTER TABLE dbo.Group_Class_Attendance ADD verification_status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Group_Attendance_Verification DEFAULT 'Accepted'
        CONSTRAINT CK_Group_Attendance_Verification CHECK (verification_status IN ('Pending','Accepted','Rejected'));
    ALTER TABLE dbo.Group_Class_Attendance DROP CONSTRAINT DF_Group_Attendance_Verification;
    ALTER TABLE dbo.Group_Class_Attendance ADD CONSTRAINT DF_Group_Attendance_Verification
        DEFAULT 'Pending' FOR verification_status;
END;
GO
IF COL_LENGTH('dbo.Group_Class_Attendance', 'rejection_reason') IS NULL
    ALTER TABLE dbo.Group_Class_Attendance ADD rejection_reason NVARCHAR(500) NULL;
IF COL_LENGTH('dbo.Group_Class_Attendance', 'submitted_date') IS NULL
    ALTER TABLE dbo.Group_Class_Attendance ADD submitted_date DATETIME2 NULL;
IF COL_LENGTH('dbo.Group_Class_Attendance', 'verified_date') IS NULL
    ALTER TABLE dbo.Group_Class_Attendance ADD verified_date DATETIME2 NULL;
IF COL_LENGTH('dbo.LT_Room_Booking', 'student_id') IS NULL
    ALTER TABLE dbo.LT_Room_Booking ADD student_id INT NULL
        CONSTRAINT FK_LT_Room_Booking_Student FOREIGN KEY REFERENCES dbo.Student(student_id);
GO
-- Notifications: keep every type that is allowed today and add the new ones.
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = N'CK_Notification_Type' AND parent_object_id = OBJECT_ID(N'dbo.Notification')
                 AND definition LIKE '%GroupFeeCreated%')
BEGIN
    DECLARE @old NVARCHAR(MAX) = (SELECT definition FROM sys.check_constraints
        WHERE name = N'CK_Notification_Type' AND parent_object_id = OBJECT_ID(N'dbo.Notification'));
    DECLARE @sql NVARCHAR(MAX) = N'ALTER TABLE dbo.Notification WITH CHECK ADD CONSTRAINT CK_Notification_Type CHECK ('
        + ISNULL(@old + N' OR ', N'') + N'notification_type IN (
            ''AttendanceSubmitted'',''AttendanceAccepted'',''AttendanceRejected'',''TutorReplacement'',
            ''LeaveRequested'',''LeaveApproved'',''LeaveRejected'',
            ''GroupFeeCreated'',''StudyGroupEnded'',''StudyGroupLeft''))';
    BEGIN TRANSACTION;
    IF @old IS NOT NULL ALTER TABLE dbo.Notification DROP CONSTRAINT CK_Notification_Type;
    EXEC sp_executesql @sql;
    COMMIT TRANSACTION;
END;
GO

-- 1. Announcements and assessment question file --------------------------------
IF OBJECT_ID(N'dbo.Announcement', N'U') IS NULL
CREATE TABLE dbo.Announcement
(
    announcement_id INT IDENTITY(1,1) PRIMARY KEY,
    title NVARCHAR(100) NOT NULL,
    message NVARCHAR(1000) NOT NULL,
    audience VARCHAR(10) NOT NULL
        CONSTRAINT CK_Announcement_Audience CHECK (audience IN ('All','Student','Tutor','Parent')),
    created_date DATETIME NOT NULL DEFAULT GETDATE()
);
IF COL_LENGTH('dbo.Assessment', 'question_file_stored') IS NULL
    ALTER TABLE dbo.Assessment ADD question_file_stored NVARCHAR(100) NULL;
IF COL_LENGTH('dbo.Assessment', 'question_file_name') IS NULL
    ALTER TABLE dbo.Assessment ADD question_file_name NVARCHAR(200) NULL;
GO

-- 2. Leave request for one class -------------------------------------------------
IF COL_LENGTH('dbo.Request', 'leave_status') IS NULL
    ALTER TABLE dbo.Request ADD leave_status VARCHAR(10) NULL
        CONSTRAINT CK_Request_LeaveStatus CHECK (leave_status IN ('Pending','Approved','Rejected'));
IF COL_LENGTH('dbo.Request', 'leave_reason') IS NULL
    ALTER TABLE dbo.Request ADD leave_reason NVARCHAR(200) NULL;
GO

-- 3. Make-up class for a study group OR for one student ----------------------------
IF EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID(N'dbo.Makeup_Class')
           AND name = 'study_group_id' AND is_nullable = 0)
    ALTER TABLE dbo.Makeup_Class ALTER COLUMN study_group_id INT NULL;
IF COL_LENGTH('dbo.Makeup_Class', 'student_id') IS NULL
    ALTER TABLE dbo.Makeup_Class ADD student_id INT NULL
        CONSTRAINT FK_Makeup_Class_Student_Owner FOREIGN KEY REFERENCES dbo.Student(student_id);
GO
IF OBJECT_ID(N'dbo.CK_Makeup_Class_Owner', N'C') IS NULL
    ALTER TABLE dbo.Makeup_Class ADD CONSTRAINT CK_Makeup_Class_Owner CHECK (
        (study_group_id IS NOT NULL AND student_id IS NULL) OR (study_group_id IS NULL AND student_id IS NOT NULL));
GO

-- 4. Study group fees ------------------------------------------------------------
IF OBJECT_ID(N'dbo.Study_Group_Fee', N'U') IS NULL
CREATE TABLE dbo.Study_Group_Fee
(
    group_fee_id INT IDENTITY(1,1) PRIMARY KEY,
    study_group_id INT NOT NULL,
    student_id INT NOT NULL,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    amount DECIMAL(10,2) NOT NULL CONSTRAINT CK_Study_Group_Fee_Amount CHECK (amount >= 0),
    sessions INT NOT NULL,
    created_date DATETIME NOT NULL DEFAULT GETDATE(),
    CONSTRAINT FK_Study_Group_Fee_Group FOREIGN KEY (study_group_id) REFERENCES dbo.Study_Group(study_group_id),
    CONSTRAINT FK_Study_Group_Fee_Student FOREIGN KEY (student_id) REFERENCES dbo.Student(student_id),
    CONSTRAINT FK_Study_Group_Fee_Tutor FOREIGN KEY (tutor_id) REFERENCES dbo.Tutor(tutor_id),
    CONSTRAINT FK_Study_Group_Fee_Course FOREIGN KEY (course_id) REFERENCES dbo.Course(course_id)
);
-- session_price NULL = recorded before group fees existed, never charged.
IF COL_LENGTH('dbo.Group_Class', 'session_price') IS NULL
    ALTER TABLE dbo.Group_Class ADD session_price DECIMAL(10,2) NULL;
-- group_fee_id NULL = not billed yet, 0 = waived by the tutor.
IF COL_LENGTH('dbo.Group_Class_Attendance', 'group_fee_id') IS NULL
    ALTER TABLE dbo.Group_Class_Attendance ADD group_fee_id INT NULL;
IF COL_LENGTH('dbo.Payment', 'group_fee_id') IS NULL
    ALTER TABLE dbo.Payment ADD group_fee_id INT NULL
        CONSTRAINT FK_Payment_Study_Group_Fee FOREIGN KEY REFERENCES dbo.Study_Group_Fee(group_fee_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Study_Group_Fee_Student' AND object_id = OBJECT_ID(N'dbo.Study_Group_Fee'))
    CREATE INDEX IX_Study_Group_Fee_Student ON dbo.Study_Group_Fee(student_id, study_group_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Payment_group_fee_id' AND object_id = OBJECT_ID(N'dbo.Payment'))
    CREATE INDEX IX_Payment_group_fee_id ON dbo.Payment(group_fee_id);
GO
PRINT 'Migration_2026_12_Features finished.';
