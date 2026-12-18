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

































Use HouseofTutorDb
Select * from Users 
Select * from Student
select * from Tutor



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

Update Course set standard_classes_per_week=1 where course_id=14
Update Course set standard_duration_weeks=16 where course_id=14
Update Course set total_standard_classes=16 where course_id=14


Update Tutor set teaching_mode='Visiting' where user_id=5
Update Tutor set Latitude='33.5973' where user_id=5
Update Tutor set Longitude='73.0479' where user_id=5

Update Tutor set Latitude='33.5973' where user_id=2
Update Tutor set Longitude='73.0479' where user_id=2


select * from Notification
delete Request where request_id>=22
Delete from Course_Leave_Settlement where settlement_id=2
Delete from Course_Leave_Settlement where student_id=10
Delete from Course_Leave_Settlement where student_id=16
Delete from Course_Leave_Settlement where tutor_id=5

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































SELECT t.tutor_id, t.Status AS TutorStatus, tc.grade_verification_status AS CourseStatus, u.account_status AS UserStatus
FROM Tutor t
JOIN [Users] u ON u.user_id = t.user_id
JOIN Tutor_Course tc ON tc.tutor_id = t.tutor_id
WHERE tc.course_id = 14;



UPDATE Student_Schedule SET [Type] = 'Long Time' WHERE student_id = 1;

SELECT tutor_id, teaching_mode, Status, Latitude, Longitude FROM Tutor WHERE tutor_id IN (1, 4);































