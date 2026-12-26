
-- STEP 0: DATABASE
CREATE DATABASE HouseofTutorDb;
GO
USE HouseofTutorDb;
GO

/* =========================================================
   LEVEL 1: Independent tables (no foreign keys)
   ========================================================= */

-- 1. Users
CREATE TABLE Users (
    user_id INT PRIMARY KEY IDENTITY(1,1),
    full_name VARCHAR(100),
    email VARCHAR(100) UNIQUE,
    phone VARCHAR(20),
    cnic VARCHAR(20),
    password VARCHAR(100),
    role VARCHAR(20) CHECK (role IN ('Student', 'Tutor', 'Admin', 'Parent')),
    account_status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Users_AccountStatus DEFAULT ('Active')
        CONSTRAINT CK_Users_AccountStatus CHECK (account_status IN ('Pending', 'Active', 'Blocked', 'Rejected')),
    account_status_changed_at DATETIME2(0) NOT NULL
        CONSTRAINT DF_Users_AccountStatusChangedAt DEFAULT (SYSUTCDATETIME())
);
GO

-- 2. Programming_Language
CREATE TABLE Programming_Language (
    language_id INT PRIMARY KEY IDENTITY(1,1),
    language_name VARCHAR(100) NOT NULL UNIQUE,
    status BIT NOT NULL DEFAULT 1
);
GO

-- 3. Course
CREATE TABLE Course (
    course_id INT PRIMARY KEY IDENTITY(1,1),
    course_title VARCHAR(100) NOT NULL,
    admin_set_min_hourly_rate DECIMAL(10,2),
    admin_set_max_hourly_rate DECIMAL(10,2),
    has_lab_component BIT NOT NULL CONSTRAINT DF_Course_HasLab DEFAULT 0,
    standard_duration_weeks INT NOT NULL,
    standard_classes_per_week INT NOT NULL,
    total_standard_classes AS (standard_duration_weeks * standard_classes_per_week) PERSISTED,
    is_programming BIT NOT NULL CONSTRAINT DF_Course_IsProgramming DEFAULT 0,
    programming_language VARCHAR(100) NULL,

    CONSTRAINT CK_Course_Duration CHECK (standard_duration_weeks > 0),
    CONSTRAINT CK_Course_ClassesPerWeek CHECK (standard_classes_per_week > 0),
    CONSTRAINT CK_Course_HourlyRate CHECK (
        admin_set_min_hourly_rate IS NULL
        OR admin_set_max_hourly_rate IS NULL
        OR admin_set_min_hourly_rate <= admin_set_max_hourly_rate
    )
);
GO

/* =========================================================
   LEVEL 2: Depend on Users / Course
   ========================================================= */

-- 4. Tutor
CREATE TABLE Tutor (
    tutor_id INT PRIMARY KEY IDENTITY(1,1),
    user_id INT,
    qualification VARCHAR(100),
    experience INT,
    location VARCHAR(MAX),
    radius INT,
    status VARCHAR(20),
    Latitude FLOAT,
    Longitude FLOAT,
    teaching_mode VARCHAR(20) NULL,

    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);
GO

-- 5. Student
CREATE TABLE Student (
    student_id INT PRIMARY KEY IDENTITY(1,1),
    user_id INT,
    status VARCHAR(20),
    location VARCHAR(MAX),
    Latitude FLOAT,
    Longitude FLOAT,
    Father_Cnic VARCHAR(20),
    fee_responsibility VARCHAR(20) NULL,

    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);
GO

-- 6. Course_Code
CREATE TABLE Course_Code (
    course_code_id INT PRIMARY KEY IDENTITY(1,1),
    course_id INT NOT NULL,
    institute VARCHAR(150) NOT NULL,
    course_code VARCHAR(50) NOT NULL,
    program VARCHAR(100) NULL,
    description VARCHAR(500) NULL,

    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    CONSTRAINT UQ_Course_Code UNIQUE (institute, course_code, program)
);
GO

-- 7. Account_Restore_Request
CREATE TABLE Account_Restore_Request (
    restore_request_id INT IDENTITY(1,1) PRIMARY KEY,
    user_id INT NOT NULL,
    request_message NVARCHAR(1000) NULL,
    request_status VARCHAR(20) NOT NULL
        CONSTRAINT DF_RestoreRequest_Status DEFAULT ('Pending'),
    requested_at DATETIME2(0) NOT NULL
        CONSTRAINT DF_RestoreRequest_RequestedAt DEFAULT (SYSUTCDATETIME()),
    reviewed_by_user_id INT NULL,
    reviewed_at DATETIME2(0) NULL,
    admin_remarks NVARCHAR(1000) NULL,

    CONSTRAINT CK_RestoreRequest_Status
        CHECK (request_status IN ('Pending', 'Approved', 'Rejected')),
    CONSTRAINT FK_RestoreRequest_User
        FOREIGN KEY (user_id) REFERENCES dbo.Users(user_id),
    CONSTRAINT FK_RestoreRequest_Reviewer
        FOREIGN KEY (reviewed_by_user_id) REFERENCES dbo.Users(user_id)
);
GO

CREATE UNIQUE INDEX UX_RestoreRequest_OnePendingPerUser
ON Account_Restore_Request(user_id)
WHERE request_status = 'Pending';
GO

-- 8. LT_Room
CREATE TABLE LT_Room (
    lt_room_id INT PRIMARY KEY IDENTITY(1,1),
    room_name VARCHAR(50) NOT NULL UNIQUE,
    capacity INT NOT NULL DEFAULT 3,
    status VARCHAR(20) NOT NULL DEFAULT 'Active'
        CHECK (status IN ('Active', 'Inactive')),
    created_date DATETIME DEFAULT GETDATE()
);
GO

/* =========================================================
   LEVEL 3: Depend on Tutor / Student / Course / LT_Room
   ========================================================= */

-- 9. Schedule (Tutor)
CREATE TABLE Schedule (
    schedule_id INT PRIMARY KEY IDENTITY(1,1),
    tutor_id INT,
    day VARCHAR(20),
    time VARCHAR(100),
    start_date DATE,
    end_date DATE,
    Type VARCHAR(50),

    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id)
);
GO

-- 10. Student_Schedule
CREATE TABLE Student_Schedule (
    schedule_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT,
    day VARCHAR(20),
    time VARCHAR(100),
    start_date DATE,
    end_date DATE,
    Type VARCHAR(50),

    FOREIGN KEY (student_id) REFERENCES Student(student_id)
);
GO

-- 11. Tutor_Course
CREATE TABLE Tutor_Course (
    tutor_id INT,
    course_id INT,
    grade VARCHAR(10),
    is_completed BIT NOT NULL DEFAULT 0,
    completed_date DATETIME NULL,
    institute VARCHAR(150) NULL,
    lab_completed BIT NULL,
    grade_verification_status VARCHAR(20) NOT NULL
        CONSTRAINT DF_TutorCourse_Verification DEFAULT 'Pending',
    verified_by INT NULL,
    verified_date DATETIME NULL,
    verification_remarks VARCHAR(500) NULL,

    CHECK (grade_verification_status IN ('Pending', 'Verified', 'Rejected')),
    FOREIGN KEY (verified_by) REFERENCES Users(user_id),

    PRIMARY KEY (tutor_id, course_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 12. Student_Course (needs Programming_Language - already created)
CREATE TABLE Student_Course (
    student_id INT,
    course_id INT,
    grade VARCHAR(10),
    preferred_language_id INT NULL,
    selected_plan_type VARCHAR(20) NULL,
    selected_duration_weeks INT NULL,
    selected_classes_per_week INT NULL,
    selected_total_classes INT NULL,

    PRIMARY KEY (student_id, course_id),
    FOREIGN KEY (preferred_language_id) REFERENCES Programming_Language(language_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    CONSTRAINT FK_StudentCourse_Student FOREIGN KEY (student_id) REFERENCES dbo.Student(student_id)
);
GO

-- 13. Student_Course_Content
CREATE TABLE Student_Course_Content (
    content_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    title VARCHAR(150) NOT NULL,
    file_name VARCHAR(255),
    file_path VARCHAR(500),
    description VARCHAR(500),
    uploaded_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 14. Feedback
CREATE TABLE Feedback (
    feedback_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT,
    tutor_id INT,
    course_id INT,
    rating INT CHECK (rating BETWEEN 1 AND 5),
    comment VARCHAR(255),
    feedback_date DATETIME DEFAULT GETDATE(),
    feedback_by NVARCHAR(20),

    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 15. Tutor_Course_Rate
CREATE TABLE Tutor_Course_Rate (
    rate_id INT PRIMARY KEY IDENTITY(1,1),
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    hourly_rate DECIMAL(10,2) NOT NULL,
    admin_set_min_hourly_rate DECIMAL(10,2),
    admin_set_max_hourly_rate DECIMAL(10,2),

    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 16. Student_Course_Fee
CREATE TABLE Student_Course_Fee (
    fee_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT NOT NULL,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    total_fee DECIMAL(10,2) NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),
    fee_responsibility VARCHAR(20) NOT NULL DEFAULT 'Parent',

    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    UNIQUE (student_id, tutor_id, course_id)
);
GO

-- 17. Payment
CREATE TABLE Payment (
    payment_id INT PRIMARY KEY IDENTITY(1,1),
    fee_id INT,
    amount DECIMAL(10,2),
    payment_type VARCHAR(20),   -- Full / Partial
    payment_date DATETIME DEFAULT GETDATE(),
    parent_status VARCHAR(20),  -- Sent
    tutor_status VARCHAR(20),   -- Pending / Received / NotReceived
    remarks VARCHAR(200),

    FOREIGN KEY (fee_id) REFERENCES Student_Course_Fee(fee_id)
);
GO

-- 18. Request_Group
CREATE TABLE Request_Group (
    request_group_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(30) NOT NULL,
    -- Searching / Accepted / Rejected / Expired / Cancelled
    current_request_id INT NULL,

    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 19. Student_Friend
CREATE TABLE Student_Friend (
    friendship_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT NOT NULL,
    friend_student_id INT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (status IN ('Pending', 'Accepted', 'Rejected', 'Blocked')),
    requested_date DATETIME DEFAULT GETDATE(),
    accepted_date DATETIME NULL,

    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (friend_student_id) REFERENCES Student(student_id),
    CHECK (student_id <> friend_student_id)
);
GO

-- 20. LT_Room_Schedule
CREATE TABLE LT_Room_Schedule (
    lt_schedule_id INT PRIMARY KEY IDENTITY(1,1),
    lt_room_id INT NOT NULL,
    day VARCHAR(20) NOT NULL,
    time VARCHAR(100) NOT NULL,
    start_date DATE NULL,
    end_date DATE NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Available'
        CHECK (status IN ('Available', 'Unavailable')),
    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (lt_room_id) REFERENCES LT_Room(lt_room_id)
);
GO

-- 21. Tutor_Previous_Teacher
CREATE TABLE Tutor_Previous_Teacher (
    previous_teacher_id INT PRIMARY KEY IDENTITY(1,1),
    tutor_id INT NOT NULL,
    teacher_name VARCHAR(150) NOT NULL,
    institute VARCHAR(150) NOT NULL,
    course_id INT NULL,
    study_year INT NULL,
    description VARCHAR(500) NULL,
    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 22. Tutor_Course_Evidence (depends on Tutor_Course)
CREATE TABLE Tutor_Course_Evidence (
    evidence_id INT PRIMARY KEY IDENTITY(1,1),
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    evidence_type VARCHAR(30) NOT NULL,
    file_name VARCHAR(255) NOT NULL,
    file_path VARCHAR(500) NOT NULL,
    uploaded_date DATETIME DEFAULT GETDATE(),
    verification_status VARCHAR(20) NOT NULL DEFAULT 'Pending',
    verified_by INT NULL,
    verified_date DATETIME NULL,
    remarks VARCHAR(500) NULL,

    FOREIGN KEY (tutor_id, course_id) REFERENCES Tutor_Course(tutor_id, course_id),
    FOREIGN KEY (verified_by) REFERENCES Users(user_id),

    CHECK (evidence_type IN ('Transcript', 'Certificate', 'Other')),
    CHECK (verification_status IN ('Pending', 'Verified', 'Rejected'))
);
GO

-- 23. Tutor_Course_Programming_Language (depends on Tutor_Course + Programming_Language)
CREATE TABLE Tutor_Course_Programming_Language (
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    language_id INT NOT NULL,

    PRIMARY KEY (tutor_id, course_id, language_id),
    FOREIGN KEY (tutor_id, course_id) REFERENCES Tutor_Course(tutor_id, course_id),
    FOREIGN KEY (language_id) REFERENCES Programming_Language(language_id)
);
GO

/* =========================================================
   LEVEL 4: Study Groups (needed BEFORE Request & LT_Room_Booking)
   ========================================================= */

-- 24. Study_Group
CREATE TABLE Study_Group (
    study_group_id INT PRIMARY KEY IDENTITY(1,1),
    group_name VARCHAR(100) NOT NULL,
    created_by_student_id INT NOT NULL,
    course_id INT NOT NULL,
    tutor_id INT NULL,
    max_students INT NOT NULL DEFAULT 10,
    status VARCHAR(20) NOT NULL DEFAULT 'Open'
        CHECK (status IN ('Open', 'Full', 'Active', 'Completed', 'Cancelled')),
    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (created_by_student_id) REFERENCES Student(student_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    CHECK (max_students <= 10)
);
GO

-- 25. Study_Group_Member
CREATE TABLE Study_Group_Member (
    group_member_id INT PRIMARY KEY IDENTITY(1,1),
    study_group_id INT NOT NULL,
    student_id INT NOT NULL,
    joined_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(20) NOT NULL DEFAULT 'Active'
        CHECK (status IN ('Active', 'Left', 'Removed')),

    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    UNIQUE (study_group_id, student_id)
);
GO

-- 26. Study_Group_Invitation
CREATE TABLE Study_Group_Invitation (
    invitation_id INT PRIMARY KEY IDENTITY(1,1),
    study_group_id INT NOT NULL,
    invited_student_id INT NOT NULL,
    invited_by_student_id INT NOT NULL,
    invitation_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (status IN ('Pending', 'Accepted', 'Rejected')),

    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id),
    FOREIGN KEY (invited_student_id) REFERENCES Student(student_id),
    FOREIGN KEY (invited_by_student_id) REFERENCES Student(student_id)
);
GO

-- 27. LT_Room_Booking
CREATE TABLE LT_Room_Booking (
    lt_booking_id INT PRIMARY KEY IDENTITY(1,1),
    lt_room_id INT NOT NULL,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    study_group_id INT NULL,
    day VARCHAR(20) NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    class_date DATE NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Booked'
        CHECK (status IN ('Booked', 'Cancelled', 'Completed')),
    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (lt_room_id) REFERENCES LT_Room(lt_room_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id),
    CHECK (start_time < end_time)
);
GO

/* =========================================================
   LEVEL 5: Request and its children
   (needs Request_Group + Study_Group, both created above)
   ========================================================= */

-- 28. Request
CREATE TABLE Request (
    request_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT,
    tutor_id INT,
    course_id INT,
    request_date DATETIME DEFAULT GETDATE(),
    Status VARCHAR(50),
    Time VARCHAR(100),
    class_date DATE,
    day VARCHAR(20),
    request_type VARCHAR(50),               -- Normal / Reschedule / Preschedule
    parent_request_id INT NULL,             -- Original class reference
    learning_mode VARCHAR(20),              -- FullTime / SpecificTime
    learning_duration INT NULL,             -- e.g. 2
    learning_duration_unit VARCHAR(20) NULL,-- Days / Weeks / Months
    request_group_id INT NULL,
    tutor_sequence INT NULL,
    response_deadline DATETIME NULL,
    study_group_id INT NULL,
    original_class_date DATE NULL,

    CONSTRAINT FK_Request_RequestGroup FOREIGN KEY (request_group_id) REFERENCES Request_Group(request_group_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    CONSTRAINT FK_Request_Study_Group FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id)
);
GO

-- 29. Request_Slot
CREATE TABLE Request_Slot (
    request_slot_id INT PRIMARY KEY IDENTITY(1,1),
    request_id INT NOT NULL,
    day VARCHAR(20) NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (request_id) REFERENCES Request(request_id),
    CHECK (start_time < end_time)
);
GO

-- 30. Request_Course_Plan
CREATE TABLE Request_Course_Plan (
    plan_id INT PRIMARY KEY IDENTITY(1,1),
    request_group_id INT NOT NULL UNIQUE,
    original_duration_weeks INT NOT NULL,
    original_classes_per_week INT NOT NULL,
    requested_duration_weeks INT NOT NULL,
    requested_classes_per_week INT NOT NULL,
    total_classes INT NOT NULL,
    plan_type VARCHAR(20) NOT NULL,
    start_date DATE NULL,
    target_end_date DATE NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Pending',
    created_date DATETIME DEFAULT GETDATE(),
    tutor_remarks VARCHAR(500) NULL,
    approved_date DATETIME NULL,
    approved_by_tutor_id INT NULL,
    class_duration_minutes INT NULL,

    CONSTRAINT FK_RequestCoursePlan_Tutor FOREIGN KEY (approved_by_tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (request_group_id) REFERENCES Request_Group(request_group_id),

    CHECK (original_duration_weeks > 0),
    CHECK (original_classes_per_week > 0),
    CHECK (requested_duration_weeks > 0),
    CHECK (requested_classes_per_week > 0),
    CHECK (total_classes > 0),
    CHECK (plan_type IN ('Normal', 'Accelerated')),
    CHECK (status IN ('Pending', 'Approved', 'Rejected', 'Active', 'Completed'))
);
GO

-- 31. Course_Plan_Session
CREATE TABLE Course_Plan_Session (
    session_id INT PRIMARY KEY IDENTITY(1,1),
    plan_id INT NOT NULL,
    class_number INT NOT NULL,
    week_number INT NOT NULL,
    class_date DATE NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Scheduled',
    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (plan_id) REFERENCES Request_Course_Plan(plan_id),
    CHECK (status IN ('Scheduled', 'Completed', 'Cancelled', 'Missed')),
    CHECK (start_time < end_time),
    UNIQUE (plan_id, class_number)
);
GO

/* =========================================================
   SEARCH INDEXES
   ========================================================= */

CREATE INDEX IX_PreviousTeacher_Name ON Tutor_Previous_Teacher(teacher_name);
CREATE INDEX IX_CourseCode_Code ON Course_Code(course_code);
CREATE INDEX IX_CourseEvidence_Status ON Tutor_Course_Evidence(verification_status);
CREATE INDEX IX_TutorCourse_Verification ON Tutor_Course(grade_verification_status);
GO


CREATE TABLE dbo.Class_Reminder
(
    reminder_id    INT           IDENTITY(1,1) NOT NULL,

    -- the confirmed class (Request with status = 'Accepted')
    request_id     INT           NOT NULL,

    -- who this reminder belongs to
    recipient_role VARCHAR(20)   NOT NULL,   -- 'Tutor' | 'Student'
    tutor_id       INT           NULL,
    student_id     INT           NULL,

    -- backend send bookkeeping
    sent_count     INT           NOT NULL
                   CONSTRAINT DF_Class_Reminder_sent_count DEFAULT (0),
    last_sent_at   DATETIME      NULL,

    -- once accepted -> backend never sends this reminder again
    is_accepted    BIT           NOT NULL
                   CONSTRAINT DF_Class_Reminder_is_accepted DEFAULT (0),
    accepted_at    DATETIME      NULL,

    created_date   DATETIME      NOT NULL
                   CONSTRAINT DF_Class_Reminder_created_date DEFAULT (getdate()),

    CONSTRAINT PK_Class_Reminder
        PRIMARY KEY CLUSTERED (reminder_id),

    -- one reminder per class per person
    CONSTRAINT UQ_Class_Reminder
        UNIQUE (request_id, recipient_role),

    CONSTRAINT FK_Class_Reminder_Request
        FOREIGN KEY (request_id) REFERENCES dbo.Request (request_id)
);
GO

-- helps the background service find "still unaccepted" rows fast
CREATE NONCLUSTERED INDEX IX_Class_Reminder_IsAccepted
    ON dbo.Class_Reminder (is_accepted)
    INCLUDE (request_id, recipient_role, tutor_id, student_id);
GO

/* =========================================================
   SEED DATA
   ========================================================= */

INSERT INTO Programming_Language (language_name)
VALUES
('C'), ('C++'), ('Java'), ('Python'), ('C#'), ('JavaScript'),
('PHP'), ('Dart'), ('Kotlin'), ('Swift'), ('SQL');
GO

INSERT INTO Users (full_name, email, phone, cnic, password, role, account_status)
VALUES ('System Admin', 'admin@houseoftutor.com', '03000000000', '0000000000000', 'Admin@123', 'Admin', 'Active');


/*
    House of Tutor: transactional Leave Course support.

    Apply to the existing HouseofTutor database before deploying the API.
    This adds one idempotency/audit row per Request_Group and extends the
    Request_Course_Plan status constraint to allow the terminal value 'Left'.
    It does not create Payment rows: the amount is recorded in the existing
    Student_Course_Fee table as the total amount due.
*/
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID(N'dbo.Course_Leave_Settlement', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Course_Leave_Settlement
    (
        settlement_id INT IDENTITY(1,1) NOT NULL,
        request_group_id INT NOT NULL,
        fee_id INT NOT NULL,
        student_id INT NOT NULL,
        tutor_id INT NOT NULL,
        course_id INT NOT NULL,
        initiated_by_user_id INT NOT NULL,
        initiated_by_role VARCHAR(20) NOT NULL,
        completed_class_count INT NOT NULL,
        completed_hours DECIMAL(10,2) NOT NULL,
        hourly_rate DECIMAL(10,2) NOT NULL,
        payable_amount DECIMAL(10,2) NOT NULL,
        created_date DATETIME2(0) NOT NULL,

        CONSTRAINT PK_Course_Leave_Settlement
            PRIMARY KEY CLUSTERED (settlement_id),
        CONSTRAINT UX_CourseLeave_RequestGroup
            UNIQUE (request_group_id),
        CONSTRAINT CK_CourseLeave_Role
            CHECK (initiated_by_role IN ('Student', 'Tutor')),
        CONSTRAINT CK_CourseLeave_NonNegative
            CHECK (completed_class_count >= 0
                AND completed_hours >= 0
                AND hourly_rate >= 0
                AND payable_amount >= 0),
        CONSTRAINT FK_CourseLeave_RequestGroup
            FOREIGN KEY (request_group_id)
            REFERENCES dbo.Request_Group(request_group_id),
        CONSTRAINT FK_CourseLeave_Fee
            FOREIGN KEY (fee_id)
            REFERENCES dbo.Student_Course_Fee(fee_id),
        CONSTRAINT FK_CourseLeave_Course
            FOREIGN KEY (course_id)
            REFERENCES dbo.Course(course_id),
        CONSTRAINT FK_CourseLeave_Student
            FOREIGN KEY (student_id)
            REFERENCES dbo.Student(student_id),
        CONSTRAINT FK_CourseLeave_Tutor
            FOREIGN KEY (tutor_id)
            REFERENCES dbo.Tutor(tutor_id),
        CONSTRAINT FK_CourseLeave_User
            FOREIGN KEY (initiated_by_user_id)
            REFERENCES dbo.Users(user_id)
    );
END;

/* Existing script uses an unnamed CHECK. Discover/drop the current course
   plan status check safely, then install a named constraint including Left. */
DECLARE @dropStatusChecks NVARCHAR(MAX) = N'';
SELECT @dropStatusChecks = @dropStatusChecks
    + N'ALTER TABLE dbo.Request_Course_Plan DROP CONSTRAINT '
    + QUOTENAME(cc.name) + N';'
FROM sys.check_constraints AS cc
WHERE cc.parent_object_id = OBJECT_ID(N'dbo.Request_Course_Plan')
  AND cc.definition LIKE N'%Pending%'
  AND cc.definition LIKE N'%Completed%';

IF LEN(@dropStatusChecks) > 0
    EXEC sys.sp_executesql @dropStatusChecks;

IF NOT EXISTS
(
    SELECT 1
    FROM sys.check_constraints
    WHERE parent_object_id = OBJECT_ID(N'dbo.Request_Course_Plan')
      AND name = N'CK_Request_Course_Plan_Status'
)
BEGIN
    ALTER TABLE dbo.Request_Course_Plan
        ADD CONSTRAINT CK_Request_Course_Plan_Status
        CHECK ([status] IN ('Pending', 'Approved', 'Rejected', 'Active', 'Completed', 'Left'));
END;

COMMIT TRANSACTION;


---------------------------------------------------------------------
/*
  House of Tutor Complaint Management schema.
  Apply to the existing HouseofTutor database after backing it up.
  Existing Users, Request and Course rows are referenced; no duplicate user/course data is stored.
*/
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID(N'dbo.Complaint', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Complaint
    (
        complaint_id INT IDENTITY(1,1) NOT NULL,
        complainant_user_id INT NOT NULL,
        accused_user_id INT NOT NULL,
        related_request_id INT NULL,
        complaint_reason VARCHAR(80) NOT NULL,
        other_reason NVARCHAR(200) NULL,
        complaint_description NVARCHAR(4000) NOT NULL,
        status VARCHAR(20) NOT NULL CONSTRAINT DF_Complaint_Status DEFAULT ('Pending'),
        admin_response NVARCHAR(4000) NULL,
        reviewed_by_user_id INT NULL,
        created_at DATETIME2(0) NOT NULL CONSTRAINT DF_Complaint_CreatedAt DEFAULT (SYSUTCDATETIME()),
        updated_at DATETIME2(0) NOT NULL CONSTRAINT DF_Complaint_UpdatedAt DEFAULT (SYSUTCDATETIME()),
        resolved_at DATETIME2(0) NULL,

        CONSTRAINT PK_Complaint PRIMARY KEY CLUSTERED (complaint_id),
        CONSTRAINT CK_Complaint_Status CHECK (status IN ('Pending','UnderReview','Resolved','Rejected')),
        CONSTRAINT CK_Complaint_NoSelfComplaint CHECK (complainant_user_id <> accused_user_id),
        CONSTRAINT CK_Complaint_Reason CHECK (complaint_reason IN
        (
            'Misbehavior / Misconduct',
            'Unprofessional Behavior',
            'Payment Issues',
            'Attendance Issues',
            'Harassment / Inappropriate Behavior',
            'Violation of Terms and Conditions',
            'Communication Issues',
            'Other'
        )),
        CONSTRAINT CK_Complaint_OtherReason CHECK
        (
            (complaint_reason <> 'Other' AND other_reason IS NULL)
            OR (complaint_reason = 'Other' AND other_reason IS NOT NULL AND LEN(LTRIM(RTRIM(other_reason))) > 0)
        ),
        CONSTRAINT FK_Complaint_Complainant FOREIGN KEY (complainant_user_id)
            REFERENCES dbo.Users(user_id),
        CONSTRAINT FK_Complaint_Accused FOREIGN KEY (accused_user_id)
            REFERENCES dbo.Users(user_id),
        CONSTRAINT FK_Complaint_Reviewer FOREIGN KEY (reviewed_by_user_id)
            REFERENCES dbo.Users(user_id),
        CONSTRAINT FK_Complaint_Request FOREIGN KEY (related_request_id)
            REFERENCES dbo.Request(request_id)
    );

    CREATE INDEX IX_Complaint_Complainant_CreatedAt
        ON dbo.Complaint(complainant_user_id, created_at DESC);
    CREATE INDEX IX_Complaint_Status_CreatedAt
        ON dbo.Complaint(status, created_at DESC);
    CREATE INDEX IX_Complaint_Accused_CreatedAt
        ON dbo.Complaint(accused_user_id, created_at DESC);
    CREATE INDEX IX_Complaint_RelatedRequestId
        ON dbo.Complaint(related_request_id);
    CREATE INDEX IX_Complaint_DuplicateCheck
        ON dbo.Complaint(complainant_user_id, accused_user_id, related_request_id, created_at DESC);
END;

IF OBJECT_ID(N'dbo.Complaint_Status_History', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Complaint_Status_History
    (
        complaint_status_history_id INT IDENTITY(1,1) NOT NULL,
        complaint_id INT NOT NULL,
        previous_status VARCHAR(20) NULL,
        new_status VARCHAR(20) NOT NULL,
        admin_response NVARCHAR(4000) NULL,
        changed_by_user_id INT NOT NULL,
        changed_by_role VARCHAR(20) NOT NULL,
        created_at DATETIME2(0) NOT NULL CONSTRAINT DF_ComplaintHistory_CreatedAt DEFAULT (SYSUTCDATETIME()),

        CONSTRAINT PK_Complaint_Status_History PRIMARY KEY CLUSTERED (complaint_status_history_id),
        CONSTRAINT CK_ComplaintHistory_NewStatus CHECK (new_status IN ('Pending','UnderReview','Resolved','Rejected')),
        CONSTRAINT CK_ComplaintHistory_PreviousStatus CHECK (previous_status IS NULL OR previous_status IN ('Pending','UnderReview','Resolved','Rejected')),
        CONSTRAINT CK_ComplaintHistory_ActorRole CHECK (changed_by_role IN ('Student','Tutor','Admin')),
        CONSTRAINT FK_ComplaintHistory_Complaint FOREIGN KEY (complaint_id)
            REFERENCES dbo.Complaint(complaint_id),
        CONSTRAINT FK_ComplaintHistory_User FOREIGN KEY (changed_by_user_id)
            REFERENCES dbo.Users(user_id)
    );

    CREATE INDEX IX_Complaint_Status_History_Complaint_CreatedAt
        ON dbo.Complaint_Status_History(complaint_id, created_at);
    CREATE INDEX IX_Complaint_Status_History_changed_by_user_id
        ON dbo.Complaint_Status_History(changed_by_user_id);
END;

IF NOT EXISTS
(
    SELECT 1 FROM sys.indexes
    WHERE object_id = OBJECT_ID(N'dbo.Complaint')
      AND name = N'IX_Complaint_reviewed_by_user_id'
)
    CREATE INDEX IX_Complaint_reviewed_by_user_id
        ON dbo.Complaint(reviewed_by_user_id);

COMMIT TRANSACTION;


/* Run once against the existing HouseofTutor database. Existing tables are reused. */
IF OBJECT_ID(N'dbo.Notification', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Notification
    (
        notification_id BIGINT IDENTITY(1,1) NOT NULL,
        user_id INT NOT NULL,
        notification_type VARCHAR(40) NOT NULL,
        title NVARCHAR(160) NOT NULL,
        message NVARCHAR(1000) NOT NULL,
        related_request_id INT NULL,
        related_payment_id INT NULL,
        related_class_id INT NULL, -- Request.request_id represents a scheduled class in this schema
        is_read BIT NOT NULL CONSTRAINT DF_Notification_IsRead DEFAULT (0),
        created_at DATETIME2(0) NOT NULL CONSTRAINT DF_Notification_CreatedAt DEFAULT (SYSUTCDATETIME()),
        read_at DATETIME2(0) NULL,
        dedupe_key VARCHAR(200) NOT NULL,
        action_route VARCHAR(80) NULL,
        action_id INT NULL,
        CONSTRAINT PK_Notification PRIMARY KEY CLUSTERED (notification_id),
        CONSTRAINT FK_Notification_User FOREIGN KEY (user_id) REFERENCES dbo.Users(user_id) ON DELETE NO ACTION,
        CONSTRAINT FK_Notification_Request FOREIGN KEY (related_request_id) REFERENCES dbo.[Request](request_id) ON DELETE NO ACTION,
        CONSTRAINT FK_Notification_Payment FOREIGN KEY (related_payment_id) REFERENCES dbo.Payment(payment_id) ON DELETE NO ACTION,
        CONSTRAINT FK_Notification_ClassRequest FOREIGN KEY (related_class_id) REFERENCES dbo.[Request](request_id) ON DELETE NO ACTION,
        CONSTRAINT CK_Notification_Type CHECK (notification_type IN
            ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder','ClassRescheduled','PaymentRecorded','PaymentConfirmed')),
        CONSTRAINT CK_Notification_ReadAt CHECK ((is_read = 0 AND read_at IS NULL) OR (is_read = 1 AND read_at IS NOT NULL))
    );
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.Notification') AND name = N'UX_Notification_User_Dedupe')
    CREATE UNIQUE INDEX UX_Notification_User_Dedupe ON dbo.Notification(user_id, dedupe_key);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.Notification') AND name = N'IX_Notification_User_Read_Created')
    CREATE INDEX IX_Notification_User_Read_Created ON dbo.Notification(user_id, is_read, created_at DESC) INCLUDE (notification_type, title);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id = OBJECT_ID(N'dbo.Notification') AND name = N'IX_Notification_CreatedAt')
    CREATE INDEX IX_Notification_CreatedAt ON dbo.Notification(created_at DESC);
GO



----------------------------------------------------------------------------------------------------------
/* =========================================================
   1. TUTOR PAYMENT ACCOUNT
   One active account per tutor.
   ========================================================= */

IF OBJECT_ID('dbo.Tutor_Payment_Account', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Tutor_Payment_Account
    (
        account_id INT IDENTITY(1,1) PRIMARY KEY,
        tutor_id INT NOT NULL,
        bank_name VARCHAR(100) NOT NULL,
        account_holder_name VARCHAR(150) NOT NULL,
        account_number VARCHAR(50) NOT NULL,
        account_type VARCHAR(20) NOT NULL
            CONSTRAINT DF_TutorPaymentAccount_Type DEFAULT ('Bank'),
        is_active BIT NOT NULL
            CONSTRAINT DF_TutorPaymentAccount_Active DEFAULT (1),
        created_at DATETIME2(0) NOT NULL
            CONSTRAINT DF_TutorPaymentAccount_Created DEFAULT (SYSUTCDATETIME()),
        updated_at DATETIME2(0) NULL,

        CONSTRAINT FK_TutorPaymentAccount_Tutor
            FOREIGN KEY (tutor_id) REFERENCES dbo.Tutor(tutor_id),

        CONSTRAINT CK_TutorPaymentAccount_Type
            CHECK (account_type IN ('Bank', 'MobileWallet'))
    );
END;
GO

IF NOT EXISTS
(
    SELECT 1 FROM sys.indexes
    WHERE name = 'UX_TutorPaymentAccount_Active'
      AND object_id = OBJECT_ID('dbo.Tutor_Payment_Account')
)
BEGIN
    CREATE UNIQUE INDEX UX_TutorPaymentAccount_Active
    ON dbo.Tutor_Payment_Account(tutor_id)
    WHERE is_active = 1;
END;
GO

/* =========================================================
   2. PARENT-STUDENT RELATIONSHIP
   parent_user_id references Users.user_id.
   student_id references Students.student_id.
   ========================================================= */

IF OBJECT_ID('dbo.Parent_Student', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Parent_Student
    (
        parent_student_id INT IDENTITY(1,1) PRIMARY KEY,
        parent_user_id INT NOT NULL,
        student_id INT NOT NULL,
        status VARCHAR(20) NOT NULL
            CONSTRAINT DF_ParentStudent_Status DEFAULT ('Active'),
        created_at DATETIME2(0) NOT NULL
            CONSTRAINT DF_ParentStudent_Created DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT FK_ParentStudent_User
            FOREIGN KEY (parent_user_id) REFERENCES dbo.Users(user_id),
        CONSTRAINT FK_ParentStudent_Student
            FOREIGN KEY (student_id) REFERENCES dbo.Student(student_id),

        CONSTRAINT CK_ParentStudent_Status
            CHECK (status IN ('Active', 'Inactive')),

        CONSTRAINT UQ_ParentStudent
            UNIQUE (parent_user_id, student_id)
    );
END;
GO

/* =========================================================
   3. PAYMENT TABLE ADDITIONS
   ========================================================= */

IF COL_LENGTH('dbo.Payment', 'submitted_by_user_id') IS NULL
    ALTER TABLE dbo.Payment ADD submitted_by_user_id INT NULL;

IF COL_LENGTH('dbo.Payment', 'transaction_reference') IS NULL
    ALTER TABLE dbo.Payment ADD transaction_reference VARCHAR(100) NULL;

IF COL_LENGTH('dbo.Payment', 'payment_proof_path') IS NULL
    ALTER TABLE dbo.Payment ADD payment_proof_path VARCHAR(500) NULL;

IF COL_LENGTH('dbo.Payment', 'payment_status') IS NULL
BEGIN
    ALTER TABLE dbo.Payment
    ADD payment_status VARCHAR(20) NOT NULL
        CONSTRAINT DF_Payment_PaymentStatus DEFAULT ('Pending');
END;

IF COL_LENGTH('dbo.Payment', 'rejection_reason') IS NULL
    ALTER TABLE dbo.Payment ADD rejection_reason NVARCHAR(500) NULL;

IF COL_LENGTH('dbo.Payment', 'reviewed_at') IS NULL
    ALTER TABLE dbo.Payment ADD reviewed_at DATETIME2(0) NULL;

IF COL_LENGTH('dbo.Payment', 'reviewed_by_tutor_id') IS NULL
    ALTER TABLE dbo.Payment ADD reviewed_by_tutor_id INT NULL;

IF COL_LENGTH('dbo.Payment', 'account_id') IS NULL
    ALTER TABLE dbo.Payment ADD account_id INT NULL;

IF COL_LENGTH('dbo.Payment', 'paid_to_bank_name') IS NULL
    ALTER TABLE dbo.Payment ADD paid_to_bank_name VARCHAR(100) NULL;

IF COL_LENGTH('dbo.Payment', 'paid_to_account_holder') IS NULL
    ALTER TABLE dbo.Payment ADD paid_to_account_holder VARCHAR(150) NULL;

IF COL_LENGTH('dbo.Payment', 'paid_to_account_number') IS NULL
    ALTER TABLE dbo.Payment ADD paid_to_account_number VARCHAR(50) NULL;
GO

/* =========================================================
   4. PAYMENT FOREIGN KEYS
   ========================================================= */

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Payment_SubmittedByUser')
    ALTER TABLE dbo.Payment
    ADD CONSTRAINT FK_Payment_SubmittedByUser
    FOREIGN KEY (submitted_by_user_id) REFERENCES dbo.Users(user_id);

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Payment_ReviewedByTutor')
    ALTER TABLE dbo.Payment
    ADD CONSTRAINT FK_Payment_ReviewedByTutor
    FOREIGN KEY (reviewed_by_tutor_id) REFERENCES dbo.Tutor(tutor_id);

IF NOT EXISTS (SELECT 1 FROM sys.foreign_keys WHERE name = 'FK_Payment_TutorPaymentAccount')
    ALTER TABLE dbo.Payment
    ADD CONSTRAINT FK_Payment_TutorPaymentAccount
    FOREIGN KEY (account_id) REFERENCES dbo.Tutor_Payment_Account(account_id);
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints WHERE name = 'CK_Payment_PaymentStatus')
BEGIN
    ALTER TABLE dbo.Payment
    ADD CONSTRAINT CK_Payment_PaymentStatus
    CHECK (payment_status IN ('Pending', 'Accepted', 'Rejected'));
END;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Payment_Fee_Status')
    CREATE INDEX IX_Payment_Fee_Status
    ON dbo.Payment(fee_id, payment_status);

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Payment_Reviewer_Status')
    CREATE INDEX IX_Payment_Reviewer_Status
    ON dbo.Payment(reviewed_by_tutor_id, payment_status);
GO


/* ============================================================================
   House of Tutor - Payment Management System UPDATE Script
   ----------------------------------------------------------------------------
   READ FIRST:
   The core payment database objects were ALREADY created (verified in
   HouseOfTutor.sql):

     1. dbo.Tutor_Payment_Account   (Tutor Account table)      - section "1. TUTOR PAYMENT ACCOUNT"
     2. dbo.Parent_Student                                    - section "2. PARENT-STUDENT RELATIONSHIP"
     3. dbo.Payment ALTER TABLE additions                     - sections "3. PAYMENT TABLE ADDITIONS"
        (submitted_by_user_id, transaction_reference, payment_proof_path,
         payment_status, rejection_reason, reviewed_at,
         reviewed_by_tutor_id, account_id, paid_to_bank_name,
         paid_to_account_holder, paid_to_account_number)
     4. Payment FKs / CK_Payment_PaymentStatus / indexes      - section "4. PAYMENT FOREIGN KEYS"
     5. dbo.Notification table (+ related_payment_id FK)      - HouseOfTutor.sql ~line 850

   THIS SCRIPT ONLY ADDS THE REMAINING CHANGES REQUIRED BY THE UPDATED
   PAYMENT WORKFLOW. It is fully idempotent - run it as many times as you
   want. Nothing here drops or rewrites existing payment data.

   REQUIRED FOR:
   - 'PaymentRejected' in-app notification type (existing CHECK constraint
     on Notification.notification_type does not include it yet).
   - Lookup index for payment history filtered by submitter.
   - Default-safe verification columns already exist; verified below.
   ========================================================================== */
/* ============================================================================
   1. NOTIFICATION: allow the 'PaymentRejected' notification type
   ----------------------------------------------------------------------------
   Existing allowed types:
     'NewTutorRequest','RequestAccepted','RequestRejected',
     'UpcomingClassReminder','ClassRescheduled',
     'PaymentRecorded','PaymentConfirmed'

   The updated payment workflow reuses:
     PaymentRecorded  -> payment submitted   (Tutor notified)
     PaymentConfirmed -> payment accepted    (Student/Parent notified)
     PaymentRejected  -> payment rejected    (Student/Parent notified)  [NEW]
   ========================================================================== */

IF EXISTS
(
    SELECT 1
    FROM sys.check_constraints
    WHERE name = N'CK_Notification_Type'
      AND parent_object_id = OBJECT_ID(N'dbo.Notification')
)
BEGIN
    ALTER TABLE dbo.Notification DROP CONSTRAINT CK_Notification_Type;
END;
GO

IF NOT EXISTS
(
    SELECT 1
    FROM sys.check_constraints
    WHERE name = N'CK_Notification_Type'
      AND parent_object_id = OBJECT_ID(N'dbo.Notification')
)
BEGIN
    ALTER TABLE dbo.Notification
    ADD CONSTRAINT CK_Notification_Type CHECK (notification_type IN
        ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder','ClassRescheduled','PaymentRecorded','PaymentConfirmed','PaymentRejected'));
END;
GO


/* ============================================================================
   2. PAYMENT: extra index for "who submitted" lookups (payment history)
   ========================================================================== */

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Payment_SubmittedBy')
    CREATE INDEX IX_Payment_SubmittedBy
    ON dbo.Payment(submitted_by_user_id)
    INCLUDE (fee_id, amount, payment_status, payment_date);
GO

/* Optional but recommended: fast outstanding-balance lookups per fee
   (only accepted payments reduce the balance). */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Payment_Fee_Accepted')
    CREATE INDEX IX_Payment_Fee_Accepted
    ON dbo.Payment(fee_id, payment_status)
    INCLUDE (amount, tutor_status);
GO


/* ============================================================================
   3. VERIFICATION OF EXISTING OBJECTS (informational only - no changes)
   ----------------------------------------------------------------------------
   Run these SELECTs to confirm your database already contains everything
   the backend expects. All should return rows.
   ========================================================================== */

-- Should return the 11 added Payment columns:
SELECT COL_NAME(OBJECT_ID('dbo.Payment'), c.column_id) AS payment_column
FROM sys.columns c
WHERE c.object_id = OBJECT_ID('dbo.Payment')
  AND c.name IN ('submitted_by_user_id','transaction_reference','payment_proof_path',
                 'payment_status','rejection_reason','reviewed_at','reviewed_by_tutor_id',
                 'account_id','paid_to_bank_name','paid_to_account_holder','paid_to_account_number')
ORDER BY 1;

-- Should return 1 row (Tutor Account table):
SELECT OBJECT_ID('dbo.Tutor_Payment_Account') AS tutor_account_table;

-- Should return 1 row (Parent_Student table):
SELECT OBJECT_ID('dbo.Parent_Student') AS parent_student_table;

-- payment_status must default to 'Pending' and only allow Pending/Accepted/Rejected:
SELECT name, definition
FROM sys.check_constraints
WHERE parent_object_id = OBJECT_ID('dbo.Payment')
  AND name = 'CK_Payment_PaymentStatus';


/* ============================================================================
   4. PAYMENT STATUS REFERENCE (used by backend + frontend)
   ----------------------------------------------------------------------------
   payment_status (new verification workflow):
     'Pending'   -> submitted by Student/Parent, awaiting tutor verification
     'Accepted'  -> tutor verified the transaction; reduces outstanding balance
     'Rejected'  -> tutor rejected; has rejection_reason; does NOT reduce balance

   tutor_status (legacy column, kept in sync for backward compatibility):
     'Pending'     <-> payment_status 'Pending'
     'Received'    <-> payment_status 'Accepted'
     'NotReceived' <-> payment_status 'Rejected'

   parent_status:
     'Sent'  -> payment submitted by Student/Parent
     'Paid'  -> payment accepted by Tutor

   BALANCE RULE (implemented in all backend queries):
     outstanding = Student_Course_Fee.total_fee
                   - SUM(Payment.amount WHERE payment_status = 'Accepted'
                                           OR tutor_status = 'Received')
   Legacy rows created before this update have tutor_status = 'Received'
   with payment_status = 'Pending'; the OR keeps them counted correctly.
   Partial payments are supported: payment_type = 'Partial' | 'Full'.
   ========================================================================== */

PRINT 'Payment system database updates applied.';
GO


SELECT name, definition
FROM sys.check_constraints
WHERE parent_object_id = OBJECT_ID('dbo.Notification')
  AND name = 'CK_Notification_Type';


  ------------------------------------------------------------------------------------------------------------
Select * from Class_Cancellation_Request
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID(N'dbo.Class_Cancellation_Request', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Class_Cancellation_Request
    (
        cancellation_id INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_Class_Cancellation_Request PRIMARY KEY,
        request_id INT NOT NULL,
        initiated_by_role VARCHAR(10) NOT NULL
            CONSTRAINT DF_Class_Cancellation_Request_initiated_by DEFAULT ('Student'),
        reason NVARCHAR(1000) NOT NULL,
        status VARCHAR(20) NOT NULL
            CONSTRAINT DF_Class_Cancellation_Request_status DEFAULT ('Pending'),
        cancellation_fee DECIMAL(10,2) NOT NULL
            CONSTRAINT DF_Class_Cancellation_Request_fee DEFAULT (0),
        is_late BIT NOT NULL
            CONSTRAINT DF_Class_Cancellation_Request_is_late DEFAULT (0),
        requested_at DATETIME2(0) NOT NULL
            CONSTRAINT DF_Class_Cancellation_Request_requested_at DEFAULT (SYSUTCDATETIME()),
        decided_at DATETIME2(0) NULL,
        tutor_response NVARCHAR(1000) NULL,
        CONSTRAINT FK_Class_Cancellation_Request_Request
            FOREIGN KEY (request_id) REFERENCES dbo.Request(request_id),
        CONSTRAINT CK_Class_Cancellation_Request_Status
            CHECK (status IN ('Pending', 'Approved', 'Rejected')),
        CONSTRAINT CK_Class_Cancellation_Request_Initiator
            CHECK (initiated_by_role IN ('Student', 'Tutor')),
        CONSTRAINT CK_Class_Cancellation_Request_Fee
            CHECK (cancellation_fee >= 0)
    );

    CREATE INDEX IX_Class_Cancellation_Request_Request
        ON dbo.Class_Cancellation_Request(request_id, requested_at DESC);

    -- Allows a new request after a previous rejection while preventing two
    -- simultaneous pending requests for one existing booking.
    CREATE UNIQUE INDEX UX_Class_Cancellation_Request_OnePendingPerBooking
        ON dbo.Class_Cancellation_Request(request_id)
        WHERE status = 'Pending';
END;

-- Upgrade an already-created version of this migration without losing history.
IF COL_LENGTH(N'dbo.Class_Cancellation_Request', N'initiated_by_role') IS NULL
BEGIN
    ALTER TABLE dbo.Class_Cancellation_Request
        ADD initiated_by_role VARCHAR(10) NOT NULL
            CONSTRAINT DF_Class_Cancellation_Request_initiated_by DEFAULT ('Student') WITH VALUES;
END;

IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id = OBJECT_ID(N'dbo.Class_Cancellation_Request')
      AND name = N'CK_Class_Cancellation_Request_Initiator'
)
BEGIN
    ALTER TABLE dbo.Class_Cancellation_Request WITH CHECK
        ADD CONSTRAINT CK_Class_Cancellation_Request_Initiator
        CHECK (initiated_by_role IN ('Student', 'Tutor'));
END;

/*
  Find and replace the existing notification_type CHECK constraint by reading
  its definition from SQL Server metadata (its generated name may differ across
  database instances). Existing notification rows are not modified.
*/
DECLARE @checkName sysname;
SELECT TOP (1) @checkName = cc.name
FROM sys.check_constraints AS cc
WHERE cc.parent_object_id = OBJECT_ID(N'dbo.Notification')
  AND cc.definition LIKE N'%notification_type%';

IF @checkName IS NOT NULL
BEGIN
    DECLARE @dropSql nvarchar(max) = N'ALTER TABLE dbo.Notification DROP CONSTRAINT ' + QUOTENAME(@checkName) + N';';
    EXEC sys.sp_executesql @dropSql;
END;

IF NOT EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE parent_object_id = OBJECT_ID(N'dbo.Notification')
      AND name = N'CK_Notification_Type_CancellationPolicy'
)
BEGIN
    ALTER TABLE dbo.Notification WITH CHECK ADD CONSTRAINT CK_Notification_Type_CancellationPolicy
    CHECK (notification_type IN
    ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder',
     'ClassRescheduled','PaymentRecorded','PaymentConfirmed','PaymentRejected',
     'ClassCancellationRequested','ClassCancellationApproved','ClassCancellationRejected'));
END;

COMMIT TRANSACTION;
GO

-- ============================================================================
-- House of Tutor — Student–Tutor Chat: database migration (STEP 1 of 3)
-- File: 01_Create_ChatMessage.sql
-- Database: HouseofTutorDb (same database as HouseOfTutor.sql)
-- ============================================================================
-- WHAT THIS SCRIPT DOES
--   Creates ONE new table: dbo.ChatMessage
--   Creates 3 indexes on that new table.
--   Creates NOTHING else. It does NOT alter, drop, or delete any existing
--   table, column, or row.
--
-- WHY A NEW TABLE IS REQUIRED (read before running)
--   The existing schema has no place to store chat messages:
--     * Notification stores one-way system alerts (user_id, title, message,
--       dedupe_key). It has a CHECK constraint that only allows 7 fixed
--       notification types, so chat messages cannot be stored there without
--       altering that constraint (risky, and it would mix two features).
--     * Request / Student / Tutor / Users store bookings and identities,
--       not message history, read state, or timestamps.
--   A single ChatMessage table is the minimum needed. A separate
--   "Conversation" table is deliberately NOT created: a conversation is
--   always the 1-to-1 pair (student_id, tutor_id), so it is derived with
--   GROUP BY instead of stored. This follows the "no unnecessary tables"
--   instruction and avoids sync problems between two tables.
--
-- HOW TO RUN (only after approval — do NOT run automatically)
--   1. Open SQL Server Management Studio (SSMS).
--   2. Connect to the same server as your API connection string
--      (appsettings.json -> ConnectionStrings:dbcs).
--   3. Select the database:  USE HouseofTutorDb;
--   4. Open this file and click Execute.
--   5. Run the VERIFY queries at the bottom of this file.
--
-- SAFETY
--   * Idempotent: if ChatMessage already exists, the CREATE TABLE block is
--     skipped, so the script can be re-run safely.
--   * No DROP / DELETE / UPDATE / ALTER on existing objects.
--   * Foreign keys use NO ACTION (like Notification) so deleting a user or
--     tutor can never silently cascade-delete chat history.
-- ============================================================================
-- ----------------------------------------------------------------------------
-- 1. CREATE TABLE dbo.ChatMessage (only if it does not already exist)
-- ----------------------------------------------------------------------------
IF OBJECT_ID(N'dbo.ChatMessage', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ChatMessage
    (
        -- Surrogate key. BIGINT matches Notification.notification_id.
        message_id        BIGINT IDENTITY(1,1) PRIMARY KEY,

        -- The student–tutor pair this message belongs to.
        -- A "conversation" = all rows with the same (student_id, tutor_id).
        student_id        INT NOT NULL,
        tutor_id          INT NOT NULL,

        -- Who sent it and who should receive it.
        -- Always Users.user_id values (same IDs used by JWT + Notification).
        sender_user_id    INT NOT NULL,
        receiver_user_id  INT NOT NULL,

        -- Optional exact booking/class context within this student–tutor pair.
        -- Nullable so the pair can discuss general matters too.
        related_request_id INT NULL,

        -- Plain text body. 2000 chars is plenty for class discussion and
        -- keeps rows small. The API enforces the same limit.
        message_text      NVARCHAR(2000) NOT NULL,

        -- Server time (UTC), set by the API on insert. Never trust client time.
        sent_at           DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),

        -- Unread tracking: is_read = 0 means the receiver has not opened
        -- the conversation yet. read_at is set when it flips to 1.
        is_read           BIT NOT NULL DEFAULT 0,
        read_at           DATETIME2(0) NULL,

        -- A user can never message themselves.
        CONSTRAINT CK_ChatMessage_NotSelf
            CHECK (sender_user_id <> receiver_user_id),

        -- Message body must contain at least one non-space character.
        CONSTRAINT CK_ChatMessage_TextNotEmpty
            CHECK (LEN(LTRIM(RTRIM(message_text))) > 0),

        -- Same read/read_at consistency rule as dbo.Notification.
        CONSTRAINT CK_ChatMessage_ReadAt
            CHECK ((is_read = 0 AND read_at IS NULL) OR (is_read = 1 AND read_at IS NOT NULL)),

        -- Reuse existing identities/relationships. No new user table.
        CONSTRAINT FK_ChatMessage_Student
            FOREIGN KEY (student_id) REFERENCES dbo.Student (student_id),
        CONSTRAINT FK_ChatMessage_Tutor
            FOREIGN KEY (tutor_id) REFERENCES dbo.Tutor (tutor_id),
        CONSTRAINT FK_ChatMessage_Sender
            FOREIGN KEY (sender_user_id) REFERENCES dbo.Users (user_id),
        CONSTRAINT FK_ChatMessage_Receiver
            FOREIGN KEY (receiver_user_id) REFERENCES dbo.Users (user_id),
        CONSTRAINT FK_ChatMessage_Request
            FOREIGN KEY (related_request_id) REFERENCES dbo.Request (request_id)
    );
END
GO

-- ----------------------------------------------------------------------------
-- 2. INDEXES (only if they do not already exist)
--    IX_ChatMessage_Conversation : history + "latest message" per pair.
--    IX_ChatMessage_Receiver_Unread : unread-count badge queries.
--    IX_ChatMessage_Sender : "messages I sent" queries.
-- ----------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ChatMessage_Conversation' AND object_id = OBJECT_ID(N'dbo.ChatMessage'))
BEGIN
    CREATE INDEX IX_ChatMessage_Conversation
        ON dbo.ChatMessage (student_id, tutor_id, sent_at, message_id);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ChatMessage_Receiver_Unread' AND object_id = OBJECT_ID(N'dbo.ChatMessage'))
BEGIN
    CREATE INDEX IX_ChatMessage_Receiver_Unread
        ON dbo.ChatMessage (receiver_user_id, is_read, sent_at);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ChatMessage_Sender' AND object_id = OBJECT_ID(N'dbo.ChatMessage'))
BEGIN
    CREATE INDEX IX_ChatMessage_Sender
        ON dbo.ChatMessage (sender_user_id, sent_at);
END
GO

-- ============================================================================
-- VERIFY (run manually after Execute — these SELECTs change nothing)
-- ============================================================================
-- 1. Table exists with the expected columns:
--    SELECT COLUMN_NAME, DATA_TYPE, IS_NULLABLE
--      FROM INFORMATION_SCHEMA.COLUMNS
--     WHERE TABLE_NAME = 'ChatMessage'
--     ORDER BY ORDINAL_POSITION;
--
-- 2. Row count starts at 0 (no existing data was touched):
--    SELECT COUNT(*) AS ChatMessageRows FROM dbo.ChatMessage;
--
-- 3. Existing tables are untouched (spot-check counts before/after):
--    SELECT COUNT(*) AS Users FROM dbo.Users;
--    SELECT COUNT(*) AS Requests FROM dbo.Request;
--    SELECT COUNT(*) AS Notifications FROM dbo.Notification;
--
-- 4. Relationship check used by the API (eligible pairs = Accepted etc.):
--    SELECT DISTINCT student_id, tutor_id, Status
--      FROM dbo.Request
--     WHERE Status IN ('Accepted','Complete','Completed','Rescheduled','Cancelled','Missed');
-- ============================================================================


IF OBJECT_ID(N'dbo.ChatMessage', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.ChatMessage
    (
        -- Surrogate key. BIGINT matches Notification.notification_id.
        message_id        BIGINT IDENTITY(1,1) PRIMARY KEY,

        -- The student–tutor pair this message belongs to.
        -- A "conversation" = all rows with the same (student_id, tutor_id).
        student_id        INT NOT NULL,
        tutor_id          INT NOT NULL,

        -- Who sent it and who should receive it.
        -- Always Users.user_id values (same IDs used by JWT + Notification).
        sender_user_id    INT NOT NULL,
        receiver_user_id  INT NOT NULL,

        -- Optional exact booking/class context within this student–tutor pair.
        -- Nullable so the pair can discuss general matters too.
        related_request_id INT NULL,

        -- Plain text body. 2000 chars is plenty for class discussion and
        -- keeps rows small. The API enforces the same limit.
        message_text      NVARCHAR(2000) NOT NULL,

        -- Server time (UTC), set by the API on insert. Never trust client time.
        sent_at           DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),

        -- Unread tracking: is_read = 0 means the receiver has not opened
        -- the conversation yet. read_at is set when it flips to 1.
        is_read           BIT NOT NULL DEFAULT 0,
        read_at           DATETIME2(0) NULL,

        -- A user can never message themselves.
        CONSTRAINT CK_ChatMessage_NotSelf
            CHECK (sender_user_id <> receiver_user_id),

        -- Message body must contain at least one non-space character.
        CONSTRAINT CK_ChatMessage_TextNotEmpty
            CHECK (LEN(LTRIM(RTRIM(message_text))) > 0),

        -- Same read/read_at consistency rule as dbo.Notification.
        CONSTRAINT CK_ChatMessage_ReadAt
            CHECK ((is_read = 0 AND read_at IS NULL) OR (is_read = 1 AND read_at IS NOT NULL)),

        -- Reuse existing identities/relationships. No new user table.
        CONSTRAINT FK_ChatMessage_Student
            FOREIGN KEY (student_id) REFERENCES dbo.Student (student_id),
        CONSTRAINT FK_ChatMessage_Tutor
            FOREIGN KEY (tutor_id) REFERENCES dbo.Tutor (tutor_id),
        CONSTRAINT FK_ChatMessage_Sender
            FOREIGN KEY (sender_user_id) REFERENCES dbo.Users (user_id),
        CONSTRAINT FK_ChatMessage_Receiver
            FOREIGN KEY (receiver_user_id) REFERENCES dbo.Users (user_id),
        CONSTRAINT FK_ChatMessage_Request
            FOREIGN KEY (related_request_id) REFERENCES dbo.Request (request_id)
    );
END
GO

-- ----------------------------------------------------------------------------
-- 2. INDEXES (only if they do not already exist)
--    IX_ChatMessage_Conversation : history + "latest message" per pair.
--    IX_ChatMessage_Receiver_Unread : unread-count badge queries.
--    IX_ChatMessage_Sender : "messages I sent" queries.
-- ----------------------------------------------------------------------------
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ChatMessage_Conversation' AND object_id = OBJECT_ID(N'dbo.ChatMessage'))
BEGIN
    CREATE INDEX IX_ChatMessage_Conversation
        ON dbo.ChatMessage (student_id, tutor_id, sent_at, message_id);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ChatMessage_Receiver_Unread' AND object_id = OBJECT_ID(N'dbo.ChatMessage'))
BEGIN
    CREATE INDEX IX_ChatMessage_Receiver_Unread
        ON dbo.ChatMessage (receiver_user_id, is_read, sent_at);
END
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_ChatMessage_Sender' AND object_id = OBJECT_ID(N'dbo.ChatMessage'))
BEGIN
    CREATE INDEX IX_ChatMessage_Sender
        ON dbo.ChatMessage (sender_user_id, sent_at);
END
GO

-- ============================================================================
-- VERIFY (run manually after Execute — these SELECTs change nothing)
-- ============================================================================
-- 1. Table exists with the expected columns:
--    SELECT COLUMN_NAME, DATA_TYPE, IS_NULLABLE
--      FROM INFORMATION_SCHEMA.COLUMNS
--     WHERE TABLE_NAME = 'ChatMessage'
--     ORDER BY ORDINAL_POSITION;
--
-- 2. Row count starts at 0 (no existing data was touched):
--    SELECT COUNT(*) AS ChatMessageRows FROM dbo.ChatMessage;
--
-- 3. Existing tables are untouched (spot-check counts before/after):
--    SELECT COUNT(*) AS Users FROM dbo.Users;
--    SELECT COUNT(*) AS Requests FROM dbo.Request;
--    SELECT COUNT(*) AS Notifications FROM dbo.Notification;
--
-- 4. Relationship check used by the API (eligible pairs = Accepted etc.):
--    SELECT DISTINCT student_id, tutor_id, Status
--      FROM dbo.Request
--     WHERE Status IN ('Accepted','Complete','Completed','Rescheduled','Cancelled','Missed');
-- ============================================================================

/* ==========================================================
   MIGRATION: Student_Favourite_Tutor
   ----------------------------------------------------------
   Feature : Favourite Tutors (House of Tutor)
   Target  : SQL Server - HouseofTutorDb
   Safety  : ADDITIVE ONLY.
             * Creates ONE new table (+ 1 index).
             * Does NOT alter, drop or truncate any existing
               table, column or record.
             * Re-runnable (idempotent): safe to execute twice.
             * Nothing is executed until YOU run this script.

   WHY A NEW TABLE IS REQUIRED
   ----------------------------------------------------------
   The "favourite tutors" list is a persistent, per-student
   many-to-many relationship between Student and Tutor. None of
   the existing tables can store it:
     - Student_Friend  links students to STUDENTS, not tutors.
     - Request / Student_Course / Student_Course_Fee represent
       bookings and enrolments. A student must be able to
       favourite a tutor WITHOUT booking or enrolling.
     - Feedback stores one-off ratings, not a saved list.
   So one junction table is the minimal, standard design. It
   REUSES the existing Student and Tutor rows (foreign keys
   only) and adds no columns to any existing table.

   Run with:
     sqlcmd -S <server> -d HouseofTutorDb -i Migration_Student_Favourite_Tutor.sql
   or paste into SSMS against HouseofTutorDb and execute.
   ========================================================== */

SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- 1. Table ---------------------------------------------------
IF OBJECT_ID('dbo.Student_Favourite_Tutor', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Student_Favourite_Tutor
    (
        favourite_id INT IDENTITY(1,1) NOT NULL,
        student_id   INT NOT NULL,
        tutor_id     INT NOT NULL,
        created_date DATETIME NOT NULL
                     CONSTRAINT DF_Student_Favourite_Tutor_CreatedDate
                     DEFAULT (GETDATE()),

        -- One tutor can appear only ONCE per student's list.
        CONSTRAINT PK_Student_Favourite_Tutor
            PRIMARY KEY (favourite_id),

        CONSTRAINT UQ_Student_Favourite_Tutor_Student_Tutor
            UNIQUE (student_id, tutor_id),

        -- Reuse the existing identities; nothing else changes.
        CONSTRAINT FK_Student_Favourite_Tutor_Student
            FOREIGN KEY (student_id) REFERENCES dbo.Student (student_id),

        CONSTRAINT FK_Student_Favourite_Tutor_Tutor
            FOREIGN KEY (tutor_id) REFERENCES dbo.Tutor (tutor_id)
    );

    -- Fast "load my favourites" lookups (always filtered by student_id).
    CREATE INDEX IX_Student_Favourite_Tutor_Student
        ON dbo.Student_Favourite_Tutor (student_id)
        INCLUDE (tutor_id, created_date);

    PRINT 'Table Student_Favourite_Tutor created.';
END
ELSE
BEGIN
    PRINT 'Table Student_Favourite_Tutor already exists - nothing to do.';
END
GO

-- 2. Verification (read-only) -------------------------------
SELECT
    TABLE_NAME   = t.name,
    COLUMN_NAME  = c.name,
    DATA_TYPE    = ty.name,
    IS_NULLABLE  = c.is_nullable
FROM sys.tables t
JOIN sys.columns c ON c.object_id = t.object_id
JOIN sys.types   ty ON ty.user_type_id = c.user_type_id
WHERE t.name = 'Student_Favourite_Tutor'
ORDER BY c.column_id;
GO

/* ==========================================================
   ROLLBACK (only if you ever need it - deletes the new table
   and its data; touches nothing else):
   DROP TABLE IF EXISTS dbo.Student_Favourite_Tutor;
   GO
   ========================================================== */

---===========================================================================================================
-- Rows that would violate the new pair/cross rules (review in Admin UI;
-- this migration deliberately does NOT auto-fix or delete them).
SELECT course_id, course_title,
       admin_set_min_hourly_rate, admin_set_max_hourly_rate
FROM dbo.Course
WHERE (admin_set_min_hourly_rate IS NOT NULL AND admin_set_min_hourly_rate <= 0)
   OR (admin_set_max_hourly_rate IS NOT NULL AND admin_set_max_hourly_rate <= 0)
   OR (admin_set_min_hourly_rate IS NOT NULL
       AND admin_set_max_hourly_rate IS NOT NULL
       AND admin_set_min_hourly_rate > admin_set_max_hourly_rate);
GO

SELECT COUNT(*) AS tutor_course_rate_rows,
       SUM(CASE WHEN admin_set_min_hourly_rate IS NULL THEN 1 ELSE 0 END)
           AS rows_without_admin_min_snapshot
FROM dbo.Tutor_Course_Rate;
GO


/* ----------------------------------------------------------------------------
   SECTION 1 — ADD COLUMNS (nullable, additive only)
   ---------------------------------------------------------------------------- */
BEGIN TRANSACTION;
SET XACT_ABORT ON;
GO

IF COL_LENGTH('dbo.Course', 'visiting_admin_set_min_hourly_rate') IS NULL
    ALTER TABLE dbo.Course
        ADD visiting_admin_set_min_hourly_rate DECIMAL(10, 2) NULL;
GO

IF COL_LENGTH('dbo.Course', 'visiting_admin_set_max_hourly_rate') IS NULL
    ALTER TABLE dbo.Course
        ADD visiting_admin_set_max_hourly_rate DECIMAL(10, 2) NULL;
GO

IF COL_LENGTH('dbo.Course', 'non_visiting_admin_set_min_hourly_rate') IS NULL
    ALTER TABLE dbo.Course
        ADD non_visiting_admin_set_min_hourly_rate DECIMAL(10, 2) NULL;
GO

IF COL_LENGTH('dbo.Course', 'non_visiting_admin_set_max_hourly_rate') IS NULL
    ALTER TABLE dbo.Course
        ADD non_visiting_admin_set_max_hourly_rate DECIMAL(10, 2) NULL;
GO

IF COL_LENGTH('dbo.Tutor_Course_Rate', 'visiting_admin_set_min_hourly_rate') IS NULL
    ALTER TABLE dbo.Tutor_Course_Rate
        ADD visiting_admin_set_min_hourly_rate DECIMAL(10, 2) NULL;
GO

IF COL_LENGTH('dbo.Tutor_Course_Rate', 'visiting_admin_set_max_hourly_rate') IS NULL
    ALTER TABLE dbo.Tutor_Course_Rate
        ADD visiting_admin_set_max_hourly_rate DECIMAL(10, 2) NULL;
GO

IF COL_LENGTH('dbo.Tutor_Course_Rate', 'non_visiting_admin_set_min_hourly_rate') IS NULL
    ALTER TABLE dbo.Tutor_Course_Rate
        ADD non_visiting_admin_set_min_hourly_rate DECIMAL(10, 2) NULL;
GO

IF COL_LENGTH('dbo.Tutor_Course_Rate', 'non_visiting_admin_set_max_hourly_rate') IS NULL
    ALTER TABLE dbo.Tutor_Course_Rate
        ADD non_visiting_admin_set_max_hourly_rate DECIMAL(10, 2) NULL;
GO


/* ----------------------------------------------------------------------------
   SECTION 2 — BACKFILL NEW COLUMNS FROM LEGACY COLUMNS
   Only NULL new columns are filled, only from the existing legacy pair on
   the SAME row. Existing values elsewhere are never overwritten.
   After this step every pre-migration subject behaves exactly as today
   (Visiting range = Non-Visiting range = legacy range) until the Admin
   differentiates them in the new Admin Subject form.
   ---------------------------------------------------------------------------- */
UPDATE dbo.Course
SET visiting_admin_set_min_hourly_rate     = admin_set_min_hourly_rate,
    visiting_admin_set_max_hourly_rate     = admin_set_max_hourly_rate,
    non_visiting_admin_set_min_hourly_rate = admin_set_min_hourly_rate,
    non_visiting_admin_set_max_hourly_rate = admin_set_max_hourly_rate
WHERE admin_set_min_hourly_rate IS NOT NULL
  AND admin_set_max_hourly_rate IS NOT NULL
  AND (visiting_admin_set_min_hourly_rate IS NULL
    OR visiting_admin_set_max_hourly_rate IS NULL
    OR non_visiting_admin_set_min_hourly_rate IS NULL
    OR non_visiting_admin_set_max_hourly_rate IS NULL);
GO

UPDATE dbo.Tutor_Course_Rate
SET visiting_admin_set_min_hourly_rate     = admin_set_min_hourly_rate,
    visiting_admin_set_max_hourly_rate     = admin_set_max_hourly_rate,
    non_visiting_admin_set_min_hourly_rate = admin_set_min_hourly_rate,
    non_visiting_admin_set_max_hourly_rate = admin_set_max_hourly_rate
WHERE admin_set_min_hourly_rate IS NOT NULL
  AND admin_set_max_hourly_rate IS NOT NULL
  AND (visiting_admin_set_min_hourly_rate IS NULL
    OR visiting_admin_set_max_hourly_rate IS NULL
    OR non_visiting_admin_set_min_hourly_rate IS NULL
    OR non_visiting_admin_set_max_hourly_rate IS NULL);
GO
-- NOTE on Tutor_Course_Rate backfill: admin_set_* there is a per-tutor
-- snapshot (bulk Admin endpoints may have set different values per tutor).
-- Copying it into both new columns preserves exactly those existing values;
-- the Course row remains the source of truth for future selections.


/* ----------------------------------------------------------------------------
   SECTION 3 — CHECK CONSTRAINTS (WITH NOCHECK: enforce new writes only;
   existing rows are reported by Section 0 / Section 4, never auto-changed)
   ---------------------------------------------------------------------------- */
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_Course_VisitingFeeRange')
    ALTER TABLE dbo.Course WITH NOCHECK
    ADD CONSTRAINT CK_Course_VisitingFeeRange CHECK (
            (visiting_admin_set_min_hourly_rate IS NULL
             AND visiting_admin_set_max_hourly_rate IS NULL)
         OR (visiting_admin_set_min_hourly_rate IS NOT NULL
             AND visiting_admin_set_max_hourly_rate IS NOT NULL
             AND visiting_admin_set_min_hourly_rate > 0
             AND visiting_admin_set_max_hourly_rate > 0
             AND visiting_admin_set_min_hourly_rate <= visiting_admin_set_max_hourly_rate)
    );
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_Course_NonVisitingFeeRange')
    ALTER TABLE dbo.Course WITH NOCHECK
    ADD CONSTRAINT CK_Course_NonVisitingFeeRange CHECK (
            (non_visiting_admin_set_min_hourly_rate IS NULL
             AND non_visiting_admin_set_max_hourly_rate IS NULL)
         OR (non_visiting_admin_set_min_hourly_rate IS NOT NULL
             AND non_visiting_admin_set_max_hourly_rate IS NOT NULL
             AND non_visiting_admin_set_min_hourly_rate > 0
             AND non_visiting_admin_set_max_hourly_rate > 0
             AND non_visiting_admin_set_min_hourly_rate <= non_visiting_admin_set_max_hourly_rate)
    );
GO

-- Visiting range must not be LOWER than Non-Visiting (strict "higher" is
-- enforced by the Admin API/UI when rates are submitted; equality remains
-- possible here only for the pre-migration backfill state).
IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_Course_VisitingGteNonVisiting')
    ALTER TABLE dbo.Course WITH NOCHECK
    ADD CONSTRAINT CK_Course_VisitingGteNonVisiting CHECK (
            visiting_admin_set_min_hourly_rate IS NULL
         OR visiting_admin_set_max_hourly_rate IS NULL
         OR non_visiting_admin_set_min_hourly_rate IS NULL
         OR non_visiting_admin_set_max_hourly_rate IS NULL
         OR (visiting_admin_set_min_hourly_rate >= non_visiting_admin_set_min_hourly_rate
             AND visiting_admin_set_max_hourly_rate >= non_visiting_admin_set_max_hourly_rate)
    );
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_TutorCourseRate_VisitingFeeRange')
    ALTER TABLE dbo.Tutor_Course_Rate WITH NOCHECK
    ADD CONSTRAINT CK_TutorCourseRate_VisitingFeeRange CHECK (
            (visiting_admin_set_min_hourly_rate IS NULL
             AND visiting_admin_set_max_hourly_rate IS NULL)
         OR (visiting_admin_set_min_hourly_rate IS NOT NULL
             AND visiting_admin_set_max_hourly_rate IS NOT NULL
             AND visiting_admin_set_min_hourly_rate > 0
             AND visiting_admin_set_max_hourly_rate > 0
             AND visiting_admin_set_min_hourly_rate <= visiting_admin_set_max_hourly_rate)
    );
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_TutorCourseRate_NonVisitingFeeRange')
    ALTER TABLE dbo.Tutor_Course_Rate WITH NOCHECK
    ADD CONSTRAINT CK_TutorCourseRate_NonVisitingFeeRange CHECK (
            (non_visiting_admin_set_min_hourly_rate IS NULL
             AND non_visiting_admin_set_max_hourly_rate IS NULL)
         OR (non_visiting_admin_set_min_hourly_rate IS NOT NULL
             AND non_visiting_admin_set_max_hourly_rate IS NOT NULL
             AND non_visiting_admin_set_min_hourly_rate > 0
             AND non_visiting_admin_set_max_hourly_rate > 0
             AND non_visiting_admin_set_min_hourly_rate <= non_visiting_admin_set_max_hourly_rate)
    );
GO

IF NOT EXISTS (SELECT 1 FROM sys.check_constraints
               WHERE name = 'CK_TutorCourseRate_VisitingGteNonVisiting')
    ALTER TABLE dbo.Tutor_Course_Rate WITH NOCHECK
    ADD CONSTRAINT CK_TutorCourseRate_VisitingGteNonVisiting CHECK (
            visiting_admin_set_min_hourly_rate IS NULL
         OR visiting_admin_set_max_hourly_rate IS NULL
         OR non_visiting_admin_set_min_hourly_rate IS NULL
         OR non_visiting_admin_set_max_hourly_rate IS NULL
         OR (visiting_admin_set_min_hourly_rate >= non_visiting_admin_set_min_hourly_rate
             AND visiting_admin_set_max_hourly_rate >= non_visiting_admin_set_max_hourly_rate)
    );
GO


/* ----------------------------------------------------------------------------
   SECTION 4 — VERIFICATION (read-only)
   ---------------------------------------------------------------------------- */
PRINT '--- Section 4: verification ---';

SELECT name AS new_column
FROM sys.columns
WHERE object_id = OBJECT_ID('dbo.Course')
  AND name IN ('visiting_admin_set_min_hourly_rate',
               'visiting_admin_set_max_hourly_rate',
               'non_visiting_admin_set_min_hourly_rate',
               'non_visiting_admin_set_max_hourly_rate')
ORDER BY name;
GO

SELECT COUNT(*)                                            AS total_courses,
       SUM(CASE WHEN visiting_admin_set_min_hourly_rate IS NULL THEN 1 ELSE 0 END)
                                                           AS courses_without_visiting_range,
       SUM(CASE WHEN non_visiting_admin_set_min_hourly_rate IS NULL THEN 1 ELSE 0 END)
                                                           AS courses_without_non_visiting_range,
       SUM(CASE WHEN visiting_admin_set_min_hourly_rate = non_visiting_admin_set_min_hourly_rate
                 AND visiting_admin_set_max_hourly_rate = non_visiting_admin_set_max_hourly_rate
                THEN 1 ELSE 0 END)                         AS courses_still_equal_backfilled
FROM dbo.Course;
GO

-- Expect 0 rows unless historical data already violates the cross-range rule
-- (constraints were added WITH NOCHECK precisely so this stays a report,
-- not a destructive fix).
SELECT course_id, course_title,
       visiting_admin_set_min_hourly_rate,
       visiting_admin_set_max_hourly_rate,
       non_visiting_admin_set_min_hourly_rate,
       non_visiting_admin_set_max_hourly_rate
FROM dbo.Course
WHERE visiting_admin_set_min_hourly_rate < non_visiting_admin_set_min_hourly_rate
   OR visiting_admin_set_max_hourly_rate < non_visiting_admin_set_max_hourly_rate;
GO

SELECT name AS check_constraint
FROM sys.check_constraints
WHERE parent_object_id IN (OBJECT_ID('dbo.Course'), OBJECT_ID('dbo.Tutor_Course_Rate'))
  AND (name LIKE 'CK_%FeeRange' OR name LIKE 'CK_%VisitingGteNonVisiting')
ORDER BY name;
GO






---===================================================================================================================
/* =========================================================
   Attendance + Course Topics + Make-Up Classes
   Run once against the existing HouseofTutor database.
   Existing tables are reused; every statement is idempotent.
   ========================================================= */

-- 1. Notification type check: allow make-up class notifications.
IF EXISTS (
    SELECT 1
    FROM sys.check_constraints
    WHERE name = N'CK_Notification_Type'
      AND parent_object_id = OBJECT_ID(N'dbo.Notification')
)
    ALTER TABLE dbo.Notification DROP CONSTRAINT CK_Notification_Type;
GO

ALTER TABLE dbo.Notification WITH CHECK
ADD CONSTRAINT CK_Notification_Type CHECK (
    notification_type IN (
        N'NewTutorRequest',
        N'RequestAccepted',
        N'RequestRejected',
        N'UpcomingClassReminder',
        N'ClassRescheduled',
        N'PaymentRecorded',
        N'PaymentConfirmed',
        N'MakeupScheduled',
        N'MakeupCancelled',
        N'ClassCancellationRequested',
        N'ClassCancellationApproved',
        N'ClassCancellationRejected',
        N'PaymentRejected'
    )
);
GO

-- 2. Course_Topic ---------------------------------------------------
IF OBJECT_ID(N'dbo.Course_Topic', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Course_Topic
    (
        topic_id INT PRIMARY KEY IDENTITY(1,1),
        course_id INT NOT NULL,
        topic_name VARCHAR(200) NOT NULL,
        description VARCHAR(500) NULL,
        topic_order INT NULL,
        status VARCHAR(20) NOT NULL DEFAULT 'Active'
            CHECK (status IN ('Active', 'Inactive')),
        created_date DATETIME DEFAULT GETDATE(),
        CONSTRAINT FK_Course_Topic_Course FOREIGN KEY (course_id) REFERENCES dbo.Course(course_id),
        CONSTRAINT UQ_Course_Topic_Name UNIQUE (course_id, topic_name)
    );
END;
GO

-- 3. Group_Class ----------------------------------------------------
IF OBJECT_ID(N'dbo.Group_Class', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Group_Class
    (
        group_class_id INT PRIMARY KEY IDENTITY(1,1),
        study_group_id INT NOT NULL,
        tutor_id INT NOT NULL,
        course_id INT NOT NULL,
        class_date DATE NOT NULL,
        start_time TIME NOT NULL,
        end_time TIME NOT NULL,
        status VARCHAR(20) NOT NULL DEFAULT 'Scheduled'
            CHECK (status IN ('Scheduled', 'Completed', 'Cancelled')),
        remarks VARCHAR(500) NULL,
        created_date DATETIME DEFAULT GETDATE(),
        CONSTRAINT FK_Group_Class_Study_Group FOREIGN KEY (study_group_id) REFERENCES dbo.Study_Group(study_group_id),
        CONSTRAINT CK_Group_Class_Time CHECK (start_time < end_time)
    );
END;
GO

IF OBJECT_ID(N'dbo.Group_Class_Topic', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Group_Class_Topic
    (
        group_class_topic_id INT PRIMARY KEY IDENTITY(1,1),
        group_class_id INT NOT NULL,
        topic_id INT NOT NULL,
        created_date DATETIME DEFAULT GETDATE(),
        CONSTRAINT FK_Group_Class_Topic_Class FOREIGN KEY (group_class_id) REFERENCES dbo.Group_Class(group_class_id) ON DELETE CASCADE,
        CONSTRAINT FK_Group_Class_Topic_Topic FOREIGN KEY (topic_id) REFERENCES dbo.Course_Topic(topic_id),
        CONSTRAINT UQ_Group_Class_Topic UNIQUE (group_class_id, topic_id)
    );
END;
GO

IF OBJECT_ID(N'dbo.Group_Class_Attendance', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Group_Class_Attendance
    (
        attendance_id INT PRIMARY KEY IDENTITY(1,1),
        group_class_id INT NOT NULL,
        student_id INT NOT NULL,
        attendance_status VARCHAR(20) NOT NULL
            CHECK (attendance_status IN ('Present', 'Absent', 'Late', 'Excused')),
        marked_by_tutor_id INT NOT NULL,
        marked_date DATETIME DEFAULT GETDATE(),
        remarks VARCHAR(300) NULL,
        CONSTRAINT FK_Group_Class_Attendance_Class FOREIGN KEY (group_class_id) REFERENCES dbo.Group_Class(group_class_id) ON DELETE CASCADE,
        CONSTRAINT UQ_Group_Class_Attendance_Student UNIQUE (group_class_id, student_id)
    );
END;
GO

-- 4. Makeup_Class ---------------------------------------------------
IF OBJECT_ID(N'dbo.Makeup_Class', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Makeup_Class
    (
        makeup_class_id INT PRIMARY KEY IDENTITY(1,1),
        tutor_id INT NOT NULL,
        course_id INT NOT NULL,
        study_group_id INT NOT NULL,
        class_date DATE NOT NULL,
        start_time TIME NOT NULL,
        end_time TIME NOT NULL,
        status VARCHAR(20) NOT NULL DEFAULT 'Scheduled'
            CHECK (status IN ('Scheduled', 'Completed', 'Cancelled')),
        remarks VARCHAR(500) NULL,
        created_date DATETIME DEFAULT GETDATE(),
        CONSTRAINT FK_Makeup_Class_Study_Group FOREIGN KEY (study_group_id) REFERENCES dbo.Study_Group(study_group_id),
        CONSTRAINT CK_Makeup_Class_Time CHECK (start_time < end_time)
    );
END;
GO

IF OBJECT_ID(N'dbo.Makeup_Class_Topic', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Makeup_Class_Topic
    (
        makeup_topic_id INT PRIMARY KEY IDENTITY(1,1),
        makeup_class_id INT NOT NULL,
        topic_id INT NOT NULL,
        CONSTRAINT FK_Makeup_Class_Topic_Class FOREIGN KEY (makeup_class_id) REFERENCES dbo.Makeup_Class(makeup_class_id) ON DELETE CASCADE,
        CONSTRAINT FK_Makeup_Class_Topic_Topic FOREIGN KEY (topic_id) REFERENCES dbo.Course_Topic(topic_id),
        CONSTRAINT UQ_Makeup_Class_Topic UNIQUE (makeup_class_id, topic_id)
    );
END;
GO

IF OBJECT_ID(N'dbo.Makeup_Class_Student', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Makeup_Class_Student
    (
        makeup_student_id INT PRIMARY KEY IDENTITY(1,1),
        makeup_class_id INT NOT NULL,
        student_id INT NOT NULL,
        invitation_status VARCHAR(20) NOT NULL DEFAULT 'Invited'
            CHECK (invitation_status IN ('Invited', 'Rejected')),
        attendance_status VARCHAR(20) NULL
            CHECK (attendance_status IN ('Present', 'Absent', 'Late', 'Excused')),
        selected_date DATETIME2 NULL,
        remarks VARCHAR(300) NULL,
        CONSTRAINT FK_Makeup_Class_Student_Class FOREIGN KEY (makeup_class_id) REFERENCES dbo.Makeup_Class(makeup_class_id) ON DELETE CASCADE,
        CONSTRAINT UQ_Makeup_Class_Student UNIQUE (makeup_class_id, student_id)
    );
END;
GO

-- Helpful look-ups.
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Group_Class_study_group_id' AND object_id = OBJECT_ID(N'dbo.Group_Class'))
    CREATE INDEX IX_Group_Class_study_group_id ON dbo.Group_Class(study_group_id);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Makeup_Class_study_group_id' AND object_id = OBJECT_ID(N'dbo.Makeup_Class'))
    CREATE INDEX IX_Makeup_Class_study_group_id ON dbo.Makeup_Class(study_group_id);
GO



-- ============================================================================
-- Adds the Visiting / Non-Visiting admin fee-range columns.
--
-- The EF model (Course + Tutor_Course_Rate) already maps these columns and
-- FeeRangeHelper / AdminController / TutorController.AddTutorCourses read and
-- write them, but no migration ever created them. Any query touching Course
-- therefore failed with:
--     Invalid column name 'VisitingAdminSetMinHourlyRate' ...
--
-- Safe to run more than once (each ADD is guarded by its own existence check).
-- ============================================================================

SET NOCOUNT ON;

-- ----------------------------------------------------------------------------
-- 1. Course
-- ----------------------------------------------------------------------------
IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Course')
      AND name = N'visiting_admin_set_min_hourly_rate'
)
    ALTER TABLE dbo.Course
        ADD visiting_admin_set_min_hourly_rate DECIMAL(10, 2) NULL;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Course')
      AND name = N'visiting_admin_set_max_hourly_rate'
)
    ALTER TABLE dbo.Course
        ADD visiting_admin_set_max_hourly_rate DECIMAL(10, 2) NULL;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Course')
      AND name = N'non_visiting_admin_set_min_hourly_rate'
)
    ALTER TABLE dbo.Course
        ADD non_visiting_admin_set_min_hourly_rate DECIMAL(10, 2) NULL;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Course')
      AND name = N'non_visiting_admin_set_max_hourly_rate'
)
    ALTER TABLE dbo.Course
        ADD non_visiting_admin_set_max_hourly_rate DECIMAL(10, 2) NULL;
GO

-- ----------------------------------------------------------------------------
-- 2. Tutor_Course_Rate (snapshot of both ranges on each tutor's rate row)
-- ----------------------------------------------------------------------------
IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Tutor_Course_Rate')
      AND name = N'visiting_admin_set_min_hourly_rate'
)
    ALTER TABLE dbo.Tutor_Course_Rate
        ADD visiting_admin_set_min_hourly_rate DECIMAL(10, 2) NULL;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Tutor_Course_Rate')
      AND name = N'visiting_admin_set_max_hourly_rate'
)
    ALTER TABLE dbo.Tutor_Course_Rate
        ADD visiting_admin_set_max_hourly_rate DECIMAL(10, 2) NULL;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Tutor_Course_Rate')
      AND name = N'non_visiting_admin_set_min_hourly_rate'
)
    ALTER TABLE dbo.Tutor_Course_Rate
        ADD non_visiting_admin_set_min_hourly_rate DECIMAL(10, 2) NULL;
GO

IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.Tutor_Course_Rate')
      AND name = N'non_visiting_admin_set_max_hourly_rate'
)
    ALTER TABLE dbo.Tutor_Course_Rate
        ADD non_visiting_admin_set_max_hourly_rate DECIMAL(10, 2) NULL;
GO

-- ----------------------------------------------------------------------------
-- 3. Backfill: subjects that only have the legacy pair get the same values in
--    both type pairs, so FeeRangeHelper resolves the same range as before.
--    (Only fills rows that are still NULL - never overwrites an admin's edit.)
-- ----------------------------------------------------------------------------
UPDATE c
SET    visiting_admin_set_min_hourly_rate      = ISNULL(c.visiting_admin_set_min_hourly_rate, c.admin_set_min_hourly_rate),
       visiting_admin_set_max_hourly_rate      = ISNULL(c.visiting_admin_set_max_hourly_rate, c.admin_set_max_hourly_rate),
       non_visiting_admin_set_min_hourly_rate  = ISNULL(c.non_visiting_admin_set_min_hourly_rate, c.admin_set_min_hourly_rate),
       non_visiting_admin_set_max_hourly_rate  = ISNULL(c.non_visiting_admin_set_max_hourly_rate, c.admin_set_max_hourly_rate)
FROM   dbo.Course c
WHERE  c.visiting_admin_set_min_hourly_rate     IS NULL
   OR  c.visiting_admin_set_max_hourly_rate     IS NULL
   OR  c.non_visiting_admin_set_min_hourly_rate IS NULL
   OR  c.non_visiting_admin_set_max_hourly_rate IS NULL;
GO

PRINT 'Visiting / Non-Visiting fee-range columns are in place.';
GO



IF EXISTS (
    SELECT 1 FROM sys.check_constraints
    WHERE name = N'CK_Notification_Type_CancellationPolicy'
      AND parent_object_id = OBJECT_ID(N'dbo.Notification')
)
    ALTER TABLE dbo.Notification DROP CONSTRAINT CK_Notification_Type_CancellationPolicy;
GO




























Use HouseofTutorDb
Select * from Student where Father_Cnic='3740541728388'
Select * from Users 
Select * from Student 
select * from Tutor
select * from Course
Select * from Student_Course where student_id=1
Update Tutor set status='Approved' where tutor_id=2
Update Tutor set Latitude='33.5973' where tutor_id=1
Update Tutor set Longitude='73.0479' where tutor_id=1

Update Tutor set radius=null where teaching_mode='Non-Visiting'
Update Tutor set Latitude=null where teaching_mode='Non-Visiting'
Update Tutor set Longitude=null where teaching_mode='Non-Visiting'
Select * from Request where Status='Complete'
Select * from Request where tutor_id=1
Select * from Request 
Select * from Course_Leave_Settlement
Select * from Request_Group
Select * from Schedule where tutor_id=1
Select * from Student_Schedule where student_id=1
Select * from Course where course_id=14
Select * from Tutor_Course where course_id=14 and tutor_id=1
Select * from Student_Course where course_id=14 and student_id=1
Select * from Student_Course_Fee
Select * from Request where tutor_id=10
Select * from Class_Reminder
Select * from Tutor_Payment_Account
Select * from Tutor_Course where tutor_id=14
select * from Notification
Select * from Tutor_Course_Evidence
select * from Class_Cancellation_Request
select * from ChatMessage
select * from Student_Favourite_Tutor
Select * from Request where course_id=1 and class_date='2026-12-28'
update Request set class_date='2026-12-23' where request_id=57
Update Request set Status='Complete' where student_id=1 and course_id=1 and Status!='Left'
Update Course set standard_classes_per_week=1 where course_id=1
Update Student_Course set selected_classes_per_week=1 where course_id=1
Update Student_Course set selected_total_classes=16 where course_id=1

Update Tutor set Latitude='33.5973' where tutor_id=14
Update Tutor set Longitude='73.0479' where tutor_id=14
Update Tutor set radius='10' where tutor_id=14
Update Tutor set teaching_mode='Visiting' where tutor_id=14

Update Tutor_Course set grade_verification_status='Verified'where tutor_id=14 and course_id=14 
Update Tutor_Course set verified_by='1'where tutor_id=14 and course_id=14
Update Tutor_Course set verified_date='2026-12-21 00:00:00.000'where tutor_id=14 and course_id=14 
Update Tutor_Course set verification_remarks='Transcript verified by admin.'where tutor_id=14 and course_id=14 

Update Course set standard_classes_per_week=1 where course_id=14
Update Course set standard_duration_weeks=16 where course_id=14
Update Course set total_standard_classes=16 where course_id=14


Update Tutor set teaching_mode='Visiting' where user_id=5
Update Tutor set Latitude='33.5973' where user_id=5
Update Tutor set Longitude='73.0479' where user_id=5

Update Tutor set Latitude='33.5973' where user_id=2
Update Tutor set Longitude='73.0479' where user_id=2
update Student set fee_responsibility='ByParent' where fee_responsibility='Parent'
update Student set fee_responsibility='ByMe' where fee_responsibility='Student'


delete Request where request_id>=22
Delete from Course_Leave_Settlement where settlement_id=2
Delete from Course_Leave_Settlement where student_id=10
Delete from Course_Leave_Settlement where student_id=16
Delete from Course_Leave_Settlement where tutor_id=5
Delete from Tutor_Course where course_id=14 and tutor_id=14
Delete from Tutor_Course_Evidence where course_id=14 and tutor_id=14

Update Request set Time='10:10 PM - 11:10 PM' where request_id=5
Update Request set class_date='2026-12-16' where request_id=5
Update Request set Day='Wednesday' where request_id=5
Update Request set Status='Complete' where request_id=10
Update Request set Status='Left' where request_id=1
Update Schedule set start_date=Null
Update Schedule set end_date=Null
Update Schedule set Type='FullTime'

Update Student_Schedule set start_date=Null
Update Student_Schedule set end_date=Null
Update Student_Schedule set Type='FullTime'

Insert into Request Values(10,10,10,GETDATE(),'Accepted','06:00 - 07:00 PM','2026-11-11','Wednesday','Normal',	NULL,'FullTime',3,'Months',10,1,GETDATE(),NULL,NULL)



Select * from Class_Reminder

Select * from Request  where student_id=1 and tutor_id=1 and course_id=14 and Status='Complete'
Update Request set Status='Complete' where student_id=1 and tutor_id=1 and course_id=14
Update Request set Status='Reschedule'  where request_id=38
Update Request set Status='Preschedule'  where request_id=37
update Student set fee_responsibility='ByMe' where student_id=1


























SELECT t.tutor_id, t.Status AS TutorStatus, tc.grade_verification_status AS CourseStatus, u.account_status AS UserStatus
FROM Tutor t
JOIN [Users] u ON u.user_id = t.user_id
JOIN Tutor_Course tc ON tc.tutor_id = t.tutor_id
WHERE tc.course_id = 14;



UPDATE Student_Schedule SET [Type] = 'Long Time' WHERE student_id = 1;

SELECT tutor_id, teaching_mode, Status, Latitude, Longitude FROM Tutor WHERE tutor_id IN (1, 4);
































-------------------------------INSERTING DATA---------------------------------------
INSERT INTO Course_Topic (course_id, topic_name, description, topic_order)
VALUES
    (1, 'Introduction to Programming and Environments', 'How programs execute, compilers vs. interpreters, IDEs, syntax errors, and basic input/output.', 1),
    (1, 'Variables, Data Types, and Constants', 'Primitive types, memory basics, type casting, naming conventions, and constants.', 2),
    (1, 'Operators and Expressions', 'Arithmetic, relational, logical, and assignment operators, operator precedence, and short-circuit evaluation.', 3),
    (1, 'Conditional Statements', 'if, else if, else, switch/match constructs, guard clauses, and boolean logic.', 4),
    (1, 'Loops and Iteration', 'for, while, and do-while loops, loop control (break/continue), nested loops, and off-by-one avoidance.', 5),
    (1, 'Functions and Modularity', 'Function declarations, parameters vs. arguments, return values, scope, lifetime, and call stack basics.', 6),
    (1, 'Arrays and Basic Collections', 'Indexing, iterating, copying, searching, and basic operations on linear collections.', 7),
    (1, 'Strings and Text Processing', 'Character encoding, string immutability/mutability, concatenation, slicing, and formatting.', 8),
    (1, 'Pointers, References, and Memory Basics', 'Stack vs. heap concepts, references/aliases, null safety, and avoiding common memory leaks.', 9),
    (1, 'Structured Data and Records', 'Structs, records, tuples, or dictionaries for grouping related fields.', 10),
    (1, 'File I/O and Error Handling', 'Reading/writing text and CSV files, exceptions vs. error codes, validation, and defensive coding.', 11),
    (1, 'Debugging, Testing, and Code Style', 'Breakpoints, trace logs, unit test basics, edge cases, refactoring, and readable documentation.', 12);
/* =========================================================
   HouseofTutorDb - SEED DATA (20 records per table)
   ---------------------------------------------------------
   Run AFTER the creation script AND the Leave-Course script.
   Run on a freshly created database (identity values start at 1).

   Notes:
   - Tutor.teaching_mode: odd tutor_id  = 'Visiting'     (travels to student, has radius)
                          even tutor_id = 'Non-Visiting' (teaches in LT rooms, radius 0)
   - Users has 41 rows (1 existing admin + 20 tutors + 20 students),
     because Tutor and Student each need 20 distinct users.
   - Programming_Language: 11 existing rows + 9 new = 20.
   - Pairing used everywhere: student i  <->  tutor i  <->  course i.
   - Passwords are plain text like the existing admin seed. Hash them in the app.
   ========================================================= */




SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID(N'dbo.Payment_Admin_Audit', N'U') IS NULL
BEGIN
    CREATE TABLE dbo.Payment_Admin_Audit
    (
        audit_id               INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_Payment_Admin_Audit PRIMARY KEY,
        payment_id             INT NOT NULL,
        admin_user_id          INT NOT NULL,
        action                 VARCHAR(30) NOT NULL,
        previous_status        VARCHAR(20) NOT NULL,
        new_status             VARCHAR(20) NOT NULL,
        confirmation_reference NVARCHAR(100) NOT NULL,
        note                   NVARCHAR(500) NULL,
        created_at             DATETIME2(0) NOT NULL
            CONSTRAINT DF_PaymentAdminAudit_Created DEFAULT (SYSUTCDATETIME()),

        CONSTRAINT FK_PaymentAdminAudit_Payment FOREIGN KEY (payment_id) REFERENCES dbo.Payment(payment_id),
        CONSTRAINT FK_PaymentAdminAudit_Admin FOREIGN KEY (admin_user_id) REFERENCES dbo.Users(user_id),
        -- a payment can be confirmed by an admin only once
        CONSTRAINT UQ_PaymentAdminAudit_Action UNIQUE (payment_id, action)
    );
END;

COMMIT TRANSACTION;
GO


SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID(N'dbo.Assessment', N'U') IS NULL
CREATE TABLE dbo.Assessment
(
    assessment_id           INT IDENTITY(1,1) CONSTRAINT PK_Assessment PRIMARY KEY,
    tutor_id                INT NOT NULL,
    course_id               INT NOT NULL,
    study_group_id          INT NULL,           -- NULL = all of the tutor's students in the course
    assessment_type         VARCHAR(20) NOT NULL,
    title                   NVARCHAR(150) NOT NULL,
    description             NVARCHAR(1000) NULL,
    instructions            NVARCHAR(2000) NULL,
    total_marks             DECIMAL(7,2) NOT NULL,
    passing_marks           DECIMAL(7,2) NOT NULL,
    assessment_date         DATE NOT NULL,
    submission_deadline     DATETIME2(0) NULL,  -- assignments only, Pakistan time
    status                  VARCHAR(10) NOT NULL CONSTRAINT DF_Assessment_Status DEFAULT ('Draft'),
    retake_of_assessment_id INT NULL,
    created_at              DATETIME2(0) NOT NULL CONSTRAINT DF_Assessment_Created DEFAULT (SYSUTCDATETIME()),
    updated_at              DATETIME2(0) NULL,
    published_at            DATETIME2(0) NULL,
    closed_at               DATETIME2(0) NULL,
    CONSTRAINT FK_Assessment_Tutor  FOREIGN KEY (tutor_id)  REFERENCES dbo.Tutor(tutor_id),
    CONSTRAINT FK_Assessment_Course FOREIGN KEY (course_id) REFERENCES dbo.Course(course_id),
    CONSTRAINT FK_Assessment_Group  FOREIGN KEY (study_group_id) REFERENCES dbo.Study_Group(study_group_id),
    CONSTRAINT FK_Assessment_Retake FOREIGN KEY (retake_of_assessment_id) REFERENCES dbo.Assessment(assessment_id),
    CONSTRAINT CK_Assessment_Type   CHECK (assessment_type IN ('Quiz','Assignment','MonthlyTest','MidTerm','Final')),
    CONSTRAINT CK_Assessment_Status CHECK (status IN ('Draft','Published','Closed')),
    CONSTRAINT CK_Assessment_Marks  CHECK (total_marks > 0 AND passing_marks >= 0 AND passing_marks <= total_marks)
);

IF OBJECT_ID(N'dbo.Assessment_Topic', N'U') IS NULL
CREATE TABLE dbo.Assessment_Topic
(
    assessment_id INT NOT NULL,
    topic_id      INT NOT NULL,
    CONSTRAINT PK_Assessment_Topic PRIMARY KEY (assessment_id, topic_id),
    CONSTRAINT FK_Assessment_Topic_Assessment FOREIGN KEY (assessment_id) REFERENCES dbo.Assessment(assessment_id) ON DELETE CASCADE,
    CONSTRAINT FK_Assessment_Topic_Topic      FOREIGN KEY (topic_id)      REFERENCES dbo.Course_Topic(topic_id)
);

-- One row per student per assessment: submission state and result.
IF OBJECT_ID(N'dbo.Assessment_Student', N'U') IS NULL
CREATE TABLE dbo.Assessment_Student
(
    assessment_student_id INT IDENTITY(1,1) CONSTRAINT PK_Assessment_Student PRIMARY KEY,
    assessment_id         INT NOT NULL,
    student_id            INT NOT NULL,
    obtained_marks        DECIMAL(7,2) NULL,
    is_absent             BIT NOT NULL CONSTRAINT DF_AssessmentStudent_Absent DEFAULT (0),
    feedback              NVARCHAR(2000) NULL,
    submitted_at          DATETIME2(0) NULL,
    is_late               BIT NOT NULL CONSTRAINT DF_AssessmentStudent_Late DEFAULT (0),
    resubmission_until    DATETIME2(0) NULL,
    reviewed_at           DATETIME2(0) NULL,
    marked_at             DATETIME2(0) NULL,
    result_published_at   DATETIME2(0) NULL,    -- NULL = draft, hidden from student/parent
    row_version           ROWVERSION,
    CONSTRAINT UQ_Assessment_Student UNIQUE (assessment_id, student_id),
    CONSTRAINT FK_AssessmentStudent_Assessment FOREIGN KEY (assessment_id) REFERENCES dbo.Assessment(assessment_id),
    CONSTRAINT FK_AssessmentStudent_Student    FOREIGN KEY (student_id)    REFERENCES dbo.Student(student_id),
    CONSTRAINT CK_AssessmentStudent_Marks CHECK (obtained_marks IS NULL OR obtained_marks >= 0),
    CONSTRAINT CK_AssessmentStudent_Absent CHECK (is_absent = 0 OR obtained_marks IS NULL)
);

IF OBJECT_ID(N'dbo.Assessment_Submission_File', N'U') IS NULL
CREATE TABLE dbo.Assessment_Submission_File
(
    file_id               INT IDENTITY(1,1) CONSTRAINT PK_Assessment_Submission_File PRIMARY KEY,
    assessment_student_id INT NOT NULL,
    original_name         NVARCHAR(255) NOT NULL,
    stored_name           VARCHAR(100) NOT NULL,  -- random name, kept outside wwwroot
    content_type          VARCHAR(100) NOT NULL,
    size_bytes            BIGINT NOT NULL,
    uploaded_at           DATETIME2(0) NOT NULL CONSTRAINT DF_SubmissionFile_Uploaded DEFAULT (SYSUTCDATETIME()),
    is_current            BIT NOT NULL CONSTRAINT DF_SubmissionFile_Current DEFAULT (1),
    CONSTRAINT FK_SubmissionFile_Student FOREIGN KEY (assessment_student_id) REFERENCES dbo.Assessment_Student(assessment_student_id)
);

IF OBJECT_ID(N'dbo.Assessment_Mark_Correction', N'U') IS NULL
CREATE TABLE dbo.Assessment_Mark_Correction
(
    correction_id         INT IDENTITY(1,1) CONSTRAINT PK_Assessment_Mark_Correction PRIMARY KEY,
    assessment_student_id INT NOT NULL,
    old_marks             DECIMAL(7,2) NULL,
    old_is_absent         BIT NOT NULL,
    new_marks             DECIMAL(7,2) NULL,
    new_is_absent         BIT NOT NULL,
    reason                NVARCHAR(500) NOT NULL,
    corrected_by_tutor_id INT NOT NULL,
    corrected_at          DATETIME2(0) NOT NULL CONSTRAINT DF_MarkCorrection_At DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_MarkCorrection_Student FOREIGN KEY (assessment_student_id) REFERENCES dbo.Assessment_Student(assessment_student_id),
    CONSTRAINT FK_MarkCorrection_Tutor   FOREIGN KEY (corrected_by_tutor_id) REFERENCES dbo.Tutor(tutor_id)
);

-- Single settings row, edited by Admin.
IF OBJECT_ID(N'dbo.Academic_Setting', N'U') IS NULL
CREATE TABLE dbo.Academic_Setting
(
    setting_id              TINYINT NOT NULL CONSTRAINT PK_Academic_Setting PRIMARY KEY
                                             CONSTRAINT CK_AcademicSetting_Single CHECK (setting_id = 1),
    weak_threshold          DECIMAL(5,2) NOT NULL,
    strong_threshold        DECIMAL(5,2) NOT NULL,
    trend_margin            DECIMAL(5,2) NOT NULL,   -- change within +/- this = "Consistent"
    deadline_reminder_hours INT NOT NULL,
    retake_policy           VARCHAR(10) NOT NULL,
    updated_by_user_id      INT NULL,
    updated_at              DATETIME2(0) NULL,
    CONSTRAINT FK_AcademicSetting_User FOREIGN KEY (updated_by_user_id) REFERENCES dbo.Users(user_id),
    CONSTRAINT CK_AcademicSetting_Range CHECK (weak_threshold BETWEEN 0 AND 100
        AND strong_threshold BETWEEN weak_threshold AND 100 AND trend_margin >= 0 AND deadline_reminder_hours > 0),
    CONSTRAINT CK_AcademicSetting_Retake CHECK (retake_policy IN ('Latest','Best','Original'))
);

-- Initial values only; Admin can change them in the app.
IF NOT EXISTS (SELECT 1 FROM dbo.Academic_Setting)
    EXEC (N'INSERT INTO dbo.Academic_Setting
          (setting_id, weak_threshold, strong_threshold, trend_margin, deadline_reminder_hours, retake_policy)
          VALUES (1, 50, 75, 5, 24, ''Latest'')');

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Assessment_Tutor_Course' AND object_id = OBJECT_ID(N'dbo.Assessment'))
    CREATE INDEX IX_Assessment_Tutor_Course ON dbo.Assessment(tutor_id, course_id, status);

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AssessmentStudent_Student' AND object_id = OBJECT_ID(N'dbo.Assessment_Student'))
    CREATE INDEX IX_AssessmentStudent_Student ON dbo.Assessment_Student(student_id, result_published_at);

/* Notification types: replace the old check constraint(s) with one list.
   WITH CHECK fails, and the whole script rolls back, if the database holds a type not listed. */
SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF OBJECT_ID(N'dbo.Assessment', N'U') IS NULL
CREATE TABLE dbo.Assessment
(
    assessment_id           INT IDENTITY(1,1) CONSTRAINT PK_Assessment PRIMARY KEY,
    tutor_id                INT NOT NULL,
    course_id               INT NOT NULL,
    study_group_id          INT NULL,           -- NULL = all of the tutor's students in the course
    assessment_type         VARCHAR(20) NOT NULL,
    title                   NVARCHAR(150) NOT NULL,
    description             NVARCHAR(1000) NULL,
    instructions            NVARCHAR(2000) NULL,
    total_marks             DECIMAL(7,2) NOT NULL,
    passing_marks           DECIMAL(7,2) NOT NULL,
    assessment_date         DATE NOT NULL,
    submission_deadline     DATETIME2(0) NULL,  -- assignments only, Pakistan time
    status                  VARCHAR(10) NOT NULL CONSTRAINT DF_Assessment_Status DEFAULT ('Draft'),
    retake_of_assessment_id INT NULL,
    created_at              DATETIME2(0) NOT NULL CONSTRAINT DF_Assessment_Created DEFAULT (SYSUTCDATETIME()),
    updated_at              DATETIME2(0) NULL,
    published_at            DATETIME2(0) NULL,
    closed_at               DATETIME2(0) NULL,
    CONSTRAINT FK_Assessment_Tutor  FOREIGN KEY (tutor_id)  REFERENCES dbo.Tutor(tutor_id),
    CONSTRAINT FK_Assessment_Course FOREIGN KEY (course_id) REFERENCES dbo.Course(course_id),
    CONSTRAINT FK_Assessment_Group  FOREIGN KEY (study_group_id) REFERENCES dbo.Study_Group(study_group_id),
    CONSTRAINT FK_Assessment_Retake FOREIGN KEY (retake_of_assessment_id) REFERENCES dbo.Assessment(assessment_id),
    CONSTRAINT CK_Assessment_Type   CHECK (assessment_type IN ('Quiz','Assignment','MonthlyTest','MidTerm','Final')),
    CONSTRAINT CK_Assessment_Status CHECK (status IN ('Draft','Published','Closed')),
    CONSTRAINT CK_Assessment_Marks  CHECK (total_marks > 0 AND passing_marks >= 0 AND passing_marks <= total_marks)
);

IF OBJECT_ID(N'dbo.Assessment_Topic', N'U') IS NULL
CREATE TABLE dbo.Assessment_Topic
(
    assessment_id INT NOT NULL,
    topic_id      INT NOT NULL,
    CONSTRAINT PK_Assessment_Topic PRIMARY KEY (assessment_id, topic_id),
    CONSTRAINT FK_Assessment_Topic_Assessment FOREIGN KEY (assessment_id) REFERENCES dbo.Assessment(assessment_id) ON DELETE CASCADE,
    CONSTRAINT FK_Assessment_Topic_Topic      FOREIGN KEY (topic_id)      REFERENCES dbo.Course_Topic(topic_id)
);

-- One row per student per assessment: submission state and result.
IF OBJECT_ID(N'dbo.Assessment_Student', N'U') IS NULL
CREATE TABLE dbo.Assessment_Student
(
    assessment_student_id INT IDENTITY(1,1) CONSTRAINT PK_Assessment_Student PRIMARY KEY,
    assessment_id         INT NOT NULL,
    student_id            INT NOT NULL,
    obtained_marks        DECIMAL(7,2) NULL,
    is_absent             BIT NOT NULL CONSTRAINT DF_AssessmentStudent_Absent DEFAULT (0),
    feedback              NVARCHAR(2000) NULL,
    submitted_at          DATETIME2(0) NULL,
    is_late               BIT NOT NULL CONSTRAINT DF_AssessmentStudent_Late DEFAULT (0),
    resubmission_until    DATETIME2(0) NULL,
    reviewed_at           DATETIME2(0) NULL,
    marked_at             DATETIME2(0) NULL,
    result_published_at   DATETIME2(0) NULL,    -- NULL = draft, hidden from student/parent
    row_version           ROWVERSION,
    CONSTRAINT UQ_Assessment_Student UNIQUE (assessment_id, student_id),
    CONSTRAINT FK_AssessmentStudent_Assessment FOREIGN KEY (assessment_id) REFERENCES dbo.Assessment(assessment_id),
    CONSTRAINT FK_AssessmentStudent_Student    FOREIGN KEY (student_id)    REFERENCES dbo.Student(student_id),
    CONSTRAINT CK_AssessmentStudent_Marks CHECK (obtained_marks IS NULL OR obtained_marks >= 0),
    CONSTRAINT CK_AssessmentStudent_Absent CHECK (is_absent = 0 OR obtained_marks IS NULL)
);

IF OBJECT_ID(N'dbo.Assessment_Submission_File', N'U') IS NULL
CREATE TABLE dbo.Assessment_Submission_File
(
    file_id               INT IDENTITY(1,1) CONSTRAINT PK_Assessment_Submission_File PRIMARY KEY,
    assessment_student_id INT NOT NULL,
    original_name         NVARCHAR(255) NOT NULL,
    stored_name           VARCHAR(100) NOT NULL,  -- random name, kept outside wwwroot
    content_type          VARCHAR(100) NOT NULL,
    size_bytes            BIGINT NOT NULL,
    uploaded_at           DATETIME2(0) NOT NULL CONSTRAINT DF_SubmissionFile_Uploaded DEFAULT (SYSUTCDATETIME()),
    is_current            BIT NOT NULL CONSTRAINT DF_SubmissionFile_Current DEFAULT (1),
    CONSTRAINT FK_SubmissionFile_Student FOREIGN KEY (assessment_student_id) REFERENCES dbo.Assessment_Student(assessment_student_id)
);

IF OBJECT_ID(N'dbo.Assessment_Mark_Correction', N'U') IS NULL
CREATE TABLE dbo.Assessment_Mark_Correction
(
    correction_id         INT IDENTITY(1,1) CONSTRAINT PK_Assessment_Mark_Correction PRIMARY KEY,
    assessment_student_id INT NOT NULL,
    old_marks             DECIMAL(7,2) NULL,
    old_is_absent         BIT NOT NULL,
    new_marks             DECIMAL(7,2) NULL,
    new_is_absent         BIT NOT NULL,
    reason                NVARCHAR(500) NOT NULL,
    corrected_by_tutor_id INT NOT NULL,
    corrected_at          DATETIME2(0) NOT NULL CONSTRAINT DF_MarkCorrection_At DEFAULT (SYSUTCDATETIME()),
    CONSTRAINT FK_MarkCorrection_Student FOREIGN KEY (assessment_student_id) REFERENCES dbo.Assessment_Student(assessment_student_id),
    CONSTRAINT FK_MarkCorrection_Tutor   FOREIGN KEY (corrected_by_tutor_id) REFERENCES dbo.Tutor(tutor_id)
);

-- Single settings row, edited by Admin.
IF OBJECT_ID(N'dbo.Academic_Setting', N'U') IS NULL
CREATE TABLE dbo.Academic_Setting
(
    setting_id              TINYINT NOT NULL CONSTRAINT PK_Academic_Setting PRIMARY KEY
                                             CONSTRAINT CK_AcademicSetting_Single CHECK (setting_id = 1),
    weak_threshold          DECIMAL(5,2) NOT NULL,
    strong_threshold        DECIMAL(5,2) NOT NULL,
    trend_margin            DECIMAL(5,2) NOT NULL,   -- change within +/- this = "Consistent"
    deadline_reminder_hours INT NOT NULL,
    retake_policy           VARCHAR(10) NOT NULL,
    updated_by_user_id      INT NULL,
    updated_at              DATETIME2(0) NULL,
    CONSTRAINT FK_AcademicSetting_User FOREIGN KEY (updated_by_user_id) REFERENCES dbo.Users(user_id),
    CONSTRAINT CK_AcademicSetting_Range CHECK (weak_threshold BETWEEN 0 AND 100
        AND strong_threshold BETWEEN weak_threshold AND 100 AND trend_margin >= 0 AND deadline_reminder_hours > 0),
    CONSTRAINT CK_AcademicSetting_Retake CHECK (retake_policy IN ('Latest','Best','Original'))
);

-- Initial values only; Admin can change them in the app.
IF NOT EXISTS (SELECT 1 FROM dbo.Academic_Setting)
    EXEC (N'INSERT INTO dbo.Academic_Setting
          (setting_id, weak_threshold, strong_threshold, trend_margin, deadline_reminder_hours, retake_policy)
          VALUES (1, 50, 75, 5, 24, ''Latest'')');

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Assessment_Tutor_Course' AND object_id = OBJECT_ID(N'dbo.Assessment'))
    CREATE INDEX IX_Assessment_Tutor_Course ON dbo.Assessment(tutor_id, course_id, status);

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_AssessmentStudent_Student' AND object_id = OBJECT_ID(N'dbo.Assessment_Student'))
    CREATE INDEX IX_AssessmentStudent_Student ON dbo.Assessment_Student(student_id, result_published_at);

/* Notification types: replace the old check constraint(s) with one list.
   WITH CHECK fails, and the whole script rolls back, if the database holds a type not listed. */
IF OBJECT_ID(N'dbo.CK_Notification_Type', N'C') IS NOT NULL
    ALTER TABLE dbo.Notification DROP CONSTRAINT CK_Notification_Type;
IF OBJECT_ID(N'dbo.CK_Notification_Type_CancellationPolicy', N'C') IS NOT NULL
    ALTER TABLE dbo.Notification DROP CONSTRAINT CK_Notification_Type_CancellationPolicy;

ALTER TABLE dbo.Notification WITH CHECK ADD CONSTRAINT CK_Notification_Type CHECK (notification_type IN
(
    'NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder','ClassRescheduled',
    'PaymentRecorded','PaymentConfirmed','PaymentRejected','MakeupScheduled','MakeupCancelled',
    'ClassCancellationRequested','ClassCancellationApproved','ClassCancellationRejected',
    'AssessmentCreated','AssignmentPublished','AssignmentDeadline','AssignmentSubmitted','AssignmentReviewed',
    'ResultPublished','AssessmentFailed','MarksCorrected','PerformanceBelowThreshold','MonthlyReportAvailable'
));

COMMIT TRANSACTION;
GO



--new tables
IF COL_LENGTH('dbo.Tutor', 'teach_outside_radius') IS NULL
BEGIN
    ALTER TABLE dbo.Tutor
        ADD teach_outside_radius BIT NOT NULL
            CONSTRAINT DF_Tutor_TeachOutsideRadius DEFAULT (0);
END
GO

-- 2) maximum_extended_radius (nullable numeric, KM)
IF COL_LENGTH('dbo.Tutor', 'maximum_extended_radius') IS NULL
BEGIN
    ALTER TABLE dbo.Tutor
        ADD maximum_extended_radius FLOAT NULL;
END
GO

-- 3) Consistency rule enforced by the database itself:
--    - feature OFF  -> maximum_extended_radius must be NULL
--    - feature ON   -> normal radius must exist (> 0) and
--                      maximum_extended_radius must be > radius.
--    Existing rows all have teach_outside_radius = 0 and
--    maximum_extended_radius = NULL, so the constraint is
--    validated against current data without failures.
IF NOT EXISTS (
    SELECT 1
    FROM sys.check_constraints
    WHERE name = 'CK_Tutor_ExtendedRadius'
      AND parent_object_id = OBJECT_ID('dbo.Tutor'))
BEGIN
    ALTER TABLE dbo.Tutor WITH CHECK
        ADD CONSTRAINT CK_Tutor_ExtendedRadius CHECK (
            (teach_outside_radius = 0 AND maximum_extended_radius IS NULL)
            OR
            (teach_outside_radius = 1
             AND radius IS NOT NULL AND radius > 0
             AND maximum_extended_radius IS NOT NULL
             AND maximum_extended_radius > radius)
        );
END
GO

-- 4) Verification
SELECT
    COL_NAME(OBJECT_ID('dbo.Tutor'), column_id) AS column_name,
    TYPE_NAME(system_type_id)                    AS data_type,
    is_nullable
FROM sys.columns
WHERE object_id = OBJECT_ID('dbo.Tutor')
  AND COL_NAME(OBJECT_ID('dbo.Tutor'), column_id)
      IN ('teach_outside_radius', 'maximum_extended_radius');
GO


/* ============================================================
   SMART TUTOR REPLACEMENT & STUDENT TRANSFER MANAGEMENT SYSTEM
   SQL Server migration for the EXISTING HouseOfTutor database.

   REVIEW BEFORE RUNNING - this script only CREATES two new tables.
   It never modifies, deletes or overwrites existing tables or data.

   Why each table is needed
   ------------------------
   1. Tutor_Replacement_Request
      Stores one row per replacement request and carries the whole
      workflow: reason, admin decision, replacement-tutor response,
      remaining-class snapshot, financial adjustment and the audit
      dates required by "Replacement History & Audit Management".
      (No existing table can hold this: Request/Request_Group model
      individual classes and plans, not replacement workflows.)

   2. Tutor_Replacement_Class_Transfer
      One row per transferred future class (existing Request.request_id).
      The UNIQUE constraint on class_request_id guarantees a class can
      never be transferred twice (business rule 13) and gives Admin a
      per-class transfer audit trail. Completed classes are NEVER
      inserted here - they stay with the previous tutor (rule 10/11).

   Existing tables REUSED (no changes): Student, Tutor, Users, Course,
   Request (classes), Request_Group, Request_Course_Plan,
   Tutor_Course, Tutor_Course_Rate, Student_Course_Fee, Payment,
   Notification, Parent_Student, Schedule, Student_Schedule, Feedback.
   ============================================================ */

USE [HouseOfTutor];   -- change to your database name if different
GO

-- ============================================================
-- 1. Tutor_Replacement_Request
-- ============================================================
IF OBJECT_ID('dbo.Tutor_Replacement_Request', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Tutor_Replacement_Request (
        replacement_request_id   INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_TutorReplacementRequest PRIMARY KEY,

        student_id               INT NOT NULL,
        course_id                INT NOT NULL,
        request_group_id         INT NULL,          -- active assignment's Request_Group (when known)

        current_tutor_id         INT NOT NULL,      -- tutor being replaced
        preferred_tutor_id       INT NULL,          -- student's preferred replacement (optional)
        assigned_tutor_id        INT NULL,          -- tutor asked to take over

        reason                   VARCHAR(60) NOT NULL,
        description              NVARCHAR(1000) NULL,

        -- Pending | Under Review | Approved | Rejected |
        -- Tutor Assignment Pending | Completed | Cancelled
        status                   VARCHAR(30) NOT NULL
            CONSTRAINT DF_TutorReplacement_Status DEFAULT ('Pending'),

        admin_remarks            NVARCHAR(1000) NULL,
        reviewed_by_user_id      INT NULL,
        reviewed_at              DATETIME2(0) NULL,

        tutor_response           VARCHAR(20) NULL,  -- Accepted | Rejected
        tutor_response_at        DATETIME2(0) NULL,
        tutor_reject_reason      NVARCHAR(500) NULL,

        -- remaining-classes snapshot (taken when Admin approves)
        total_classes            INT NULL,
        completed_classes        INT NULL,
        remaining_classes        INT NULL,
        transferred_classes      INT NULL
            CONSTRAINT DF_TutorReplacement_Transferred DEFAULT (0),

        -- financial adjustment (Admin-reviewed, never auto-charged)
        previous_hourly_rate     DECIMAL(10,2) NULL,
        new_hourly_rate          DECIMAL(10,2) NULL,
        fee_difference           DECIMAL(12,2) NULL,   -- (new - previous) * remaining
        financial_status         VARCHAR(30) NULL,     -- None | Pending Approval | Approved | Rejected
        financial_reviewed_by    INT NULL,
        financial_reviewed_at    DATETIME2(0) NULL,
        financial_remarks        NVARCHAR(500) NULL,

        request_date             DATETIME2(0) NOT NULL
            CONSTRAINT DF_TutorReplacement_RequestDate DEFAULT (SYSUTCDATETIME()),
        approval_date            DATETIME2(0) NULL,
        transfer_date            DATETIME2(0) NULL,

        CONSTRAINT FK_TutorReplacement_Student
            FOREIGN KEY (student_id) REFERENCES dbo.Student(student_id),
        CONSTRAINT FK_TutorReplacement_Course
            FOREIGN KEY (course_id) REFERENCES dbo.Course(course_id),
        CONSTRAINT FK_TutorReplacement_CurrentTutor
            FOREIGN KEY (current_tutor_id) REFERENCES dbo.Tutor(tutor_id),
        CONSTRAINT FK_TutorReplacement_PreferredTutor
            FOREIGN KEY (preferred_tutor_id) REFERENCES dbo.Tutor(tutor_id),
        CONSTRAINT FK_TutorReplacement_AssignedTutor
            FOREIGN KEY (assigned_tutor_id) REFERENCES dbo.Tutor(tutor_id),

        CONSTRAINT CK_TutorReplacement_Status CHECK (
            status IN ('Pending','Under Review','Approved','Rejected',
                       'Tutor Assignment Pending','Completed','Cancelled')),
        CONSTRAINT CK_TutorReplacement_TutorResponse CHECK (
            tutor_response IS NULL OR tutor_response IN ('Accepted','Rejected')),
        CONSTRAINT CK_TutorReplacement_FinancialStatus CHECK (
            financial_status IS NULL OR
            financial_status IN ('None','Pending Approval','Approved','Rejected')),
        CONSTRAINT CK_TutorReplacement_DifferentTutors CHECK (
            (preferred_tutor_id IS NULL OR preferred_tutor_id <> current_tutor_id) AND
            (assigned_tutor_id  IS NULL OR assigned_tutor_id  <> current_tutor_id))
    );

    -- Business rule 2 (DB-enforced): a student can never have two active
    -- replacement requests for the same assignment.
    CREATE UNIQUE INDEX UX_TutorReplacement_OneActivePerAssignment
        ON dbo.Tutor_Replacement_Request (student_id, course_id, current_tutor_id)
        WHERE status IN ('Pending','Under Review','Approved','Tutor Assignment Pending');

    CREATE INDEX IX_TutorReplacement_Status
        ON dbo.Tutor_Replacement_Request (status);
    CREATE INDEX IX_TutorReplacement_AssignedTutor
        ON dbo.Tutor_Replacement_Request (assigned_tutor_id);
END
GO

-- ============================================================
-- 2. Tutor_Replacement_Class_Transfer
-- ============================================================
IF OBJECT_ID('dbo.Tutor_Replacement_Class_Transfer', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.Tutor_Replacement_Class_Transfer (
        class_transfer_id       INT IDENTITY(1,1) NOT NULL
            CONSTRAINT PK_TutorReplacementClassTransfer PRIMARY KEY,

        replacement_request_id  INT NOT NULL,
        class_request_id        INT NOT NULL,      -- existing Request.request_id (a future class)
        from_tutor_id           INT NOT NULL,
        to_tutor_id             INT NOT NULL,
        transferred_at          DATETIME2(0) NOT NULL
            CONSTRAINT DF_ClassTransfer_TransferredAt DEFAULT (SYSUTCDATETIME()),

        CONSTRAINT FK_ClassTransfer_Replacement
            FOREIGN KEY (replacement_request_id)
            REFERENCES dbo.Tutor_Replacement_Request(replacement_request_id),
        CONSTRAINT FK_ClassTransfer_Class
            FOREIGN KEY (class_request_id) REFERENCES dbo.Request(request_id),
        CONSTRAINT FK_ClassTransfer_FromTutor
            FOREIGN KEY (from_tutor_id) REFERENCES dbo.Tutor(tutor_id),
        CONSTRAINT FK_ClassTransfer_ToTutor
            FOREIGN KEY (to_tutor_id) REFERENCES dbo.Tutor(tutor_id),

        -- Business rule 13 (DB-enforced): the same class can never
        -- be transferred more than once.
        CONSTRAINT UQ_ClassTransfer_OncePerClass UNIQUE (class_request_id)
    );
END
GO
/* ============================================================
   TUTOR REPLACEMENT - TRANSFER DIAGNOSTIC
   Run this against your live HouseOfTutor database (read-only,
   changes NOTHING). Every section prints OK or PROBLEM.
   If any line says PROBLEM, run TutorReplacement_Migration.sql
   (or the printed fix) and try the tutor accept again.
   ============================================================ */
USE [HouseOfTutor];
GO

PRINT '--- 1. Tables exist -----------------------------------';
SELECT
    CASE WHEN OBJECT_ID('dbo.Tutor_Replacement_Request','U') IS NULL
         THEN 'PROBLEM: Tutor_Replacement_Request is MISSING - run TutorReplacement_Migration.sql'
         ELSE 'OK: Tutor_Replacement_Request exists' END AS request_table,
    CASE WHEN OBJECT_ID('dbo.Tutor_Replacement_Class_Transfer','U') IS NULL
         THEN 'PROBLEM: Tutor_Replacement_Class_Transfer is MISSING - run TutorReplacement_Migration.sql'
         ELSE 'OK: Tutor_Replacement_Class_Transfer exists' END AS transfer_table;
GO

PRINT '--- 2. Transfer table columns -------------------------';
SELECT c.name AS column_name, t.name AS data_type, c.max_length, c.is_nullable
FROM sys.columns c
JOIN sys.types t ON t.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('dbo.Tutor_Replacement_Class_Transfer')
ORDER BY c.column_id;
-- Expected: class_transfer_id (int), replacement_request_id (int),
--           class_request_id (int), from_tutor_id (int), to_tutor_id (int),
--           transferred_at (datetime2)
GO

PRINT '--- 3. Unique index preventing double transfer ---------';
SELECT
    CASE WHEN EXISTS (SELECT 1 FROM sys.indexes
                       WHERE object_id = OBJECT_ID('dbo.Tutor_Replacement_Class_Transfer')
                         AND is_unique = 1
                         AND name = 'UQ_ClassTransfer_OncePerClass')
         THEN 'OK: UQ_ClassTransfer_OncePerClass exists'
         ELSE 'PROBLEM: UQ_ClassTransfer_OncePerClass is MISSING' END AS transfer_unique_index;
GO

PRINT '--- 4. Request table columns used by the transfer ------';
SELECT
    CASE WHEN EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Request') AND name = 'tutor_id')
         THEN 'OK: Request.tutor_id exists' ELSE 'PROBLEM: Request.tutor_id MISSING' END AS request_tutor_column,
    CASE WHEN EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('dbo.Request_Course_Plan') AND name = 'approved_by_tutor_id')
         THEN 'OK: Request_Course_Plan.approved_by_tutor_id exists' ELSE 'PROBLEM: approved_by_tutor_id MISSING' END AS plan_column;
GO

PRINT '--- 5. CHECK constraints allow Completed/Accepted ------';
SELECT name, definition
FROM sys.check_constraints
WHERE parent_object_id = OBJECT_ID('dbo.Tutor_Replacement_Request');
-- The status check MUST include ''Completed''; tutor_response MUST allow ''Accepted''.
GO

PRINT '--- 6. Triggers on Request (could block the transfer) --';
SELECT
    CASE WHEN EXISTS (SELECT 1 FROM sys.triggers WHERE parent_id = OBJECT_ID('dbo.Request'))
         THEN 'PROBLEM: Request has trigger(s) - list below, they may block the transfer'
         ELSE 'OK: no triggers on Request' END AS request_triggers;
SELECT name AS trigger_name FROM sys.triggers WHERE parent_id = OBJECT_ID('dbo.Request');
GO

PRINT '--- 7. Current replacement requests --------------------';
SELECT replacement_request_id, student_id, course_id, current_tutor_id,
       assigned_tutor_id, status, tutor_response, transferred_classes,
       financial_status, request_date, transfer_date
FROM dbo.Tutor_Replacement_Request
ORDER BY replacement_request_id DESC;
GO

PRINT '--- 8. Existing class transfers -------------------------';
SELECT class_transfer_id, replacement_request_id, class_request_id,
       from_tutor_id, to_tutor_id, transferred_at
FROM dbo.Tutor_Replacement_Class_Transfer
ORDER BY class_transfer_id DESC;
GO


-- ============================================================
-- Verification
-- ============================================================
SELECT name FROM sys.tables
WHERE name IN ('Tutor_Replacement_Request', 'Tutor_Replacement_Class_Transfer');
GO



Select * from Users
select * from Tutor





GO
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
GO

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
