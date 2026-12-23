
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

USE HouseofTutorDb;
GO

IF EXISTS (SELECT 1 FROM Tutor) OR (SELECT COUNT(*) FROM Users) > 1
BEGIN
    RAISERROR('Seed aborted: tables already contain data. Run on a freshly created database.', 16, 1);
    SET NOEXEC ON;
END
GO

SET NOCOUNT ON;
SET LANGUAGE us_english;
SET DATEFORMAT ymd;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

/* ---------- 1. Users (user_id 1 = admin already exists) ---------- */
INSERT INTO Users (full_name, email, phone, cnic, password, role)
SELECT v.full_name,
       LOWER(REPLACE(v.full_name, ' ', '.')) + '@houseoftutor.com',
       '03' + CHOOSE(v.n % 4 + 1, '00', '12', '45', '33') + RIGHT('0000000' + CAST(1000000 + v.n * 7919 AS VARCHAR(10)), 7),
       '37405' + RIGHT('00000000' + CAST(10000000 + v.n * 1234567 AS VARCHAR(12)), 8),
       'Pass@123',
       v.role
FROM (VALUES
    (2,  'Ali Raza',         'Tutor'),
    (3,  'Hina Malik',       'Tutor'),
    (4,  'Usman Tariq',      'Tutor'),
    (5,  'Ayesha Siddiqui',  'Tutor'),
    (6,  'Bilal Ahmed',      'Tutor'),
    (7,  'Sana Javed',       'Tutor'),
    (8,  'Hamza Sheikh',     'Tutor'),
    (9,  'Maryam Aslam',     'Tutor'),
    (10, 'Farhan Qureshi',   'Tutor'),
    (11, 'Zainab Hussain',   'Tutor'),
    (12, 'Imran Butt',       'Tutor'),
    (13, 'Nida Farooq',      'Tutor'),
    (14, 'Kamran Akhtar',    'Tutor'),
    (15, 'Rabia Khan',       'Tutor'),
    (16, 'Shahzaib Mirza',   'Tutor'),
    (17, 'Hira Anwar',       'Tutor'),
    (18, 'Talha Mehmood',    'Tutor'),
    (19, 'Mehwish Rauf',     'Tutor'),
    (20, 'Adeel Nawaz',      'Tutor'),
    (21, 'Sidra Yousaf',     'Tutor'),
    (22, 'Ahmed Khan',       'Student'),
    (23, 'Fatima Noor',      'Student'),
    (24, 'Hassan Ali',       'Student'),
    (25, 'Laiba Imran',      'Student'),
    (26, 'Daniyal Shah',     'Student'),
    (27, 'Eman Fatima',      'Student'),
    (28, 'Rehan Iqbal',      'Student'),
    (29, 'Areeba Saleem',    'Student'),
    (30, 'Faizan Cheema',    'Student'),
    (31, 'Mahnoor Zahid',    'Student'),
    (32, 'Owais Rehman',     'Student'),
    (33, 'Kinza Abbas',      'Student'),
    (34, 'Saad Ghani',       'Student'),
    (35, 'Noor ul Ain',      'Student'),
    (36, 'Haris Baig',       'Student'),
    (37, 'Zoya Tahir',       'Student'),
    (38, 'Arslan Dar',       'Student'),
    (39, 'Anam Riaz',        'Student'),
    (40, 'Taimoor Gill',     'Student'),
    (41, 'Iqra Bashir',      'Student')
) AS v(n, full_name, role)
ORDER BY v.n;

/* ---------- 2. Programming_Language (11 exist, add 9 = 20) ---------- */
INSERT INTO Programming_Language (language_name)
VALUES ('Ruby'), ('Go'), ('Rust'), ('TypeScript'), ('R'),
       ('MATLAB'), ('Scala'), ('Perl'), ('Assembly');

/* ---------- 3. Course ---------- */
INSERT INTO Course (course_title, admin_set_min_hourly_rate, admin_set_max_hourly_rate, has_lab_component,
                    standard_duration_weeks, standard_classes_per_week, is_programming, programming_language)
VALUES
('Programming Fundamentals',        600, 1500, 1, 16, 3, 1, 'C++'),
('Object Oriented Programming',     700, 1800, 1, 16, 3, 1, 'Java'),
('Data Structures and Algorithms',  800, 2000, 1, 16, 3, 1, 'C++'),
('Database Systems',                700, 1800, 1, 16, 3, 1, 'SQL'),
('Web Engineering',                 800, 2000, 1, 12, 3, 1, 'JavaScript'),
('Mobile App Development',          900, 2200, 1, 12, 3, 1, 'Dart'),
('Python Programming',              600, 1600, 1,  8, 3, 1, 'Python'),
('Software Engineering',            700, 1800, 0, 16, 2, 0, NULL),
('Discrete Mathematics',            600, 1500, 0, 12, 2, 0, NULL),
('Calculus and Analytical Geometry',500, 1400, 0, 16, 3, 0, NULL),
('Linear Algebra',                  500, 1400, 0, 12, 2, 0, NULL),
('Probability and Statistics',      500, 1400, 0, 12, 2, 0, NULL),
('Applied Physics',                 500, 1500, 1, 16, 2, 0, NULL),
('Digital Logic Design',            700, 1700, 1, 12, 3, 0, NULL),
('Operating Systems',               800, 2000, 1, 16, 3, 0, NULL),
('Computer Networks',               800, 2000, 1, 16, 3, 0, NULL),
('Artificial Intelligence',        1000, 2500, 1, 16, 2, 0, NULL),
('Differential Equations',          500, 1400, 0, 12, 2, 0, NULL),
('Financial Accounting',            500, 1300, 0, 12, 2, 0, NULL),
('Technical and Business Writing',  400, 1200, 0,  8, 2, 0, NULL);

/* ---------- 4. Tutor (odd = Visiting, even = Non-Visiting) ---------- */
INSERT INTO Tutor (user_id, qualification, experience, location, radius, status, Latitude, Longitude, teaching_mode)
VALUES
(2,  'MS Computer Science',      5,  'Satellite Town, Rawalpindi',         10, 'Active', 33.6420, 73.0650, 'Visiting'),
(3,  'BS Software Engineering',  3,  'Bahria Town Phase 4, Rawalpindi',     0, 'Active', 33.5230, 73.1210, 'Non-Visiting'),
(4,  'MS Data Science',          6,  'I-8 Markaz, Islamabad',              12, 'Active', 33.6670, 73.0750, 'Visiting'),
(5,  'MS Computer Science',      9,  'F-10, Islamabad',                     0, 'Active', 33.6960, 73.0110, 'Non-Visiting'),
(6,  'BS Computer Science',      4,  'Chaklala Scheme 3, Rawalpindi',       8, 'Active', 33.6100, 73.0990, 'Visiting'),
(7,  'MS Software Engineering',  7,  'G-11, Islamabad',                     0, 'Active', 33.6630, 72.9710, 'Non-Visiting'),
(8,  'BS Information Technology',2,  'Saddar, Rawalpindi',                  6, 'Active', 33.5973, 73.0479, 'Visiting'),
(9,  'MS Software Engineering',  8,  'DHA Phase 2, Islamabad',              0, 'Active', 33.5280, 73.1380, 'Non-Visiting'),
(10, 'MS Mathematics',           6,  'Westridge, Rawalpindi',              10, 'Active', 33.5980, 73.0260, 'Visiting'),
(11, 'MSc Mathematics',          5,  'H-13, Islamabad',                     0, 'Active', 33.6560, 72.9500, 'Non-Visiting'),
(12, 'MS Mathematics',           10, 'Commercial Market, Rawalpindi',      15, 'Active', 33.5960, 73.0540, 'Visiting'),
(13, 'MS Statistics',            4,  'PWD Housing Society, Islamabad',      0, 'Active', 33.5710, 73.1450, 'Non-Visiting'),
(14, 'MS Applied Physics',       6,  'Peshawar Road, Rawalpindi',           8, 'Active', 33.6040, 73.0010, 'Visiting'),
(15, 'BS Electrical Engineering',3,  'Rehmanabad, Rawalpindi',              0, 'Active', 33.6300, 73.0690, 'Non-Visiting'),
(16, 'MS Computer Science',      8,  'Adiala Road, Rawalpindi',            12, 'Active', 33.5600, 73.0700, 'Visiting'),
(17, 'BS Telecommunication',     2,  'Murree Road, Rawalpindi',             0, 'Active', 33.6280, 73.0580, 'Non-Visiting'),
(18, 'PhD Computer Science',     12, 'Tench Bhatta, Rawalpindi',           10, 'Active', 33.6130, 73.0320, 'Visiting'),
(19, 'MS Mathematics',           5,  'Gulzar-e-Quaid, Rawalpindi',          0, 'Active', 33.6190, 73.0860, 'Non-Visiting'),
(20, 'MBA Finance',              7,  'Dhoke Kala Khan, Rawalpindi',         7, 'Active', 33.6180, 73.0480, 'Visiting'),
(21, 'MA English',               6,  'G-10, Islamabad',                     0, 'Active', 33.6780, 73.0000, 'Non-Visiting');

/* ---------- 5. Student ---------- */
INSERT INTO Student (user_id, status, location, Latitude, Longitude, Father_Cnic, fee_responsibility)
SELECT v.u, 'Active', v.loc, v.lat, v.lon,
       '37405' + RIGHT('00000000' + CAST(20000000 + v.u * 987654 AS VARCHAR(12)), 8),
       v.fee
FROM (VALUES
    (22, 'Saddar, Rawalpindi',              33.5973, 73.0479, 'Parent'),
    (23, 'Satellite Town, Rawalpindi',      33.6400, 73.0630, 'Parent'),
    (24, 'Bahria Town Phase 7, Rawalpindi', 33.5180, 73.1100, 'Student'),
    (25, 'Chaklala Scheme 3, Rawalpindi',   33.6090, 73.0970, 'Parent'),
    (26, 'I-8, Islamabad',                  33.6650, 73.0730, 'Parent'),
    (27, 'F-8, Islamabad',                  33.7090, 73.0360, 'Student'),
    (28, 'G-9, Islamabad',                  33.6890, 73.0290, 'Parent'),
    (29, 'G-11, Islamabad',                 33.6620, 72.9730, 'Parent'),
    (30, 'Westridge, Rawalpindi',           33.5990, 73.0240, 'Student'),
    (31, 'Peshawar Road, Rawalpindi',       33.6030, 73.0030, 'Parent'),
    (32, 'Commercial Market, Rawalpindi',   33.5950, 73.0530, 'Parent'),
    (33, 'Rehmanabad, Rawalpindi',          33.6310, 73.0680, 'Student'),
    (34, 'Murree Road, Rawalpindi',         33.6270, 73.0560, 'Parent'),
    (35, 'Adiala Road, Rawalpindi',         33.5590, 73.0690, 'Parent'),
    (36, 'DHA Phase 1, Islamabad',          33.5450, 73.1400, 'Student'),
    (37, 'H-13, Islamabad',                 33.6570, 72.9520, 'Parent'),
    (38, 'Tench Bhatta, Rawalpindi',        33.6120, 73.0300, 'Parent'),
    (39, 'PWD, Islamabad',                  33.5720, 73.1440, 'Student'),
    (40, 'Dhoke Kala Khan, Rawalpindi',     33.6170, 73.0470, 'Parent'),
    (41, 'Gulraiz Housing Scheme, Rawalpindi', 33.5890, 73.1080, 'Parent')
) AS v(u, loc, lat, lon, fee)
ORDER BY v.u;

/* ---------- 6. Course_Code ---------- */
INSERT INTO Course_Code (course_id, institute, course_code, program, description)
VALUES
(1,  'FAST-NUCES Islamabad',         'CS1002',   'BS Computer Science',      'Programming Fundamentals'),
(2,  'FAST-NUCES Islamabad',         'CS1004',   'BS Computer Science',      'Object Oriented Programming'),
(3,  'FAST-NUCES Islamabad',         'CS2001',   'BS Computer Science',      'Data Structures'),
(4,  'FAST-NUCES Islamabad',         'CS2005',   'BS Computer Science',      'Database Systems'),
(5,  'COMSATS University Islamabad', 'CSC337',   'BS Software Engineering',  'Web Engineering'),
(6,  'COMSATS University Islamabad', 'CSC436',   'BS Software Engineering',  'Mobile Application Development'),
(7,  'NUST Islamabad',               'CS-110',   'BS Data Science',          'Python Programming'),
(8,  'NUST Islamabad',               'SE-221',   'BS Software Engineering',  'Software Engineering'),
(9,  'FAST-NUCES Islamabad',         'MT1008',   'BS Computer Science',      'Discrete Structures'),
(10, 'FAST-NUCES Islamabad',         'MT1003',   'BS Computer Science',      'Calculus and Analytical Geometry'),
(11, 'COMSATS University Islamabad', 'MTH231',   'BS Computer Science',      'Linear Algebra'),
(12, 'COMSATS University Islamabad', 'MTH262',   'BS Computer Science',      'Probability and Statistics'),
(13, 'NUST Islamabad',               'PHY-102',  'BS Electrical Engineering','Applied Physics'),
(14, 'UET Taxila',                   'EE-221',   'BS Computer Engineering',  'Digital Logic Design'),
(15, 'FAST-NUCES Islamabad',         'CS2006',   'BS Computer Science',      'Operating Systems'),
(16, 'FAST-NUCES Islamabad',         'CS3001',   'BS Computer Science',      'Computer Networks'),
(17, 'Air University Islamabad',     'CS-370',   'BS Artificial Intelligence','Artificial Intelligence'),
(18, 'NUST Islamabad',               'MATH-203', 'BS Electrical Engineering','Differential Equations'),
(19, 'Air University Islamabad',     'ACC-101',  'BBA',                      'Financial Accounting'),
(20, 'Air University Islamabad',     'ENG-205',  'BBA',                      'Technical and Business Writing');

/* ---------- 7. Account_Restore_Request (users 12-21 tutors, 32-41 students) ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Account_Restore_Request (user_id, request_message, request_status, requested_at,
                                     reviewed_by_user_id, reviewed_at, admin_remarks)
SELECT x.uid,
       CHOOSE(n.i % 4 + 1,
              N'Please restore my account. The block was a misunderstanding.',
              N'I could not log in after my account was blocked, kindly review.',
              N'I have updated my profile details, please reactivate my account.',
              N'I apologise for the issue and request my account to be restored.'),
       x.st,
       DATEADD(DAY, -n.i, CAST('20261210 09:00' AS DATETIME2(0))),
       CASE WHEN x.st = 'Pending' THEN NULL ELSE 1 END,
       CASE WHEN x.st = 'Pending' THEN NULL ELSE DATEADD(HOUR, 20, DATEADD(DAY, -n.i, CAST('20261210 09:00' AS DATETIME2(0)))) END,
       CASE x.st WHEN 'Approved' THEN N'Verified identity. Account restored.'
                 WHEN 'Rejected' THEN N'Request rejected after review of policy violation.'
                 ELSE NULL END
FROM n
CROSS APPLY (SELECT CASE n.i % 3 WHEN 0 THEN 'Pending' WHEN 1 THEN 'Approved' ELSE 'Rejected' END AS st,
                    CASE WHEN n.i <= 10 THEN n.i + 11 ELSE n.i + 21 END AS uid) x
ORDER BY n.i;

UPDATE Users
SET account_status = 'Blocked', account_status_changed_at = SYSUTCDATETIME()
WHERE user_id IN (SELECT user_id FROM Account_Restore_Request WHERE request_status IN ('Pending', 'Rejected'));

/* ---------- 8. LT_Room ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO LT_Room (room_name, capacity, status)
SELECT 'LT-' + CAST(100 + n.i AS VARCHAR(10)),
       CHOOSE(n.i % 4 + 1, 3, 5, 8, 10),
       CASE WHEN n.i > 18 THEN 'Inactive' ELSE 'Active' END
FROM n ORDER BY n.i;

/* ---------- 9. Schedule (tutor) ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Schedule (tutor_id, [day], [time], start_date, end_date, Type)
SELECT n.i,
       CHOOSE(n.i % 6 + 1, 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'),
       CHOOSE(n.i % 4 + 1, '04:00 PM - 05:00 PM', '05:00 PM - 06:00 PM', '06:00 PM - 07:00 PM', '07:00 PM - 08:00 PM'),
       CAST('20261101' AS DATE), CAST('20270430' AS DATE), 'Regular'
FROM n ORDER BY n.i;

/* ---------- 10. Student_Schedule ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Student_Schedule (student_id, [day], [time], start_date, end_date, Type)
SELECT n.i,
       CHOOSE(n.i % 6 + 1, 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'),
       CHOOSE(n.i % 4 + 1, '04:00 PM - 05:00 PM', '05:00 PM - 06:00 PM', '06:00 PM - 07:00 PM', '07:00 PM - 08:00 PM'),
       CAST('20261101' AS DATE), CAST('20270430' AS DATE), 'Regular'
FROM n ORDER BY n.i;

/* ---------- 11. Tutor_Course (tutor i teaches course i) ---------- */
INSERT INTO Tutor_Course (tutor_id, course_id, grade, is_completed, completed_date, institute, lab_completed,
                          grade_verification_status, verified_by, verified_date, verification_remarks)
SELECT c.course_id, c.course_id,
       CHOOSE(c.course_id % 4 + 1, 'A', 'A-', 'B+', 'A'),
       1,
       DATEADD(MONTH, -(c.course_id + 6), CAST('20261001' AS DATETIME)),
       CHOOSE(c.course_id % 5 + 1, 'FAST-NUCES Islamabad', 'COMSATS University Islamabad', 'NUST Islamabad',
                                   'Air University Islamabad', 'UET Taxila'),
       CASE WHEN c.has_lab_component = 1 THEN 1 ELSE NULL END,
       st.v,
       CASE WHEN st.v = 'Pending' THEN NULL ELSE 1 END,
       CASE WHEN st.v = 'Pending' THEN NULL ELSE DATEADD(DAY, -c.course_id, CAST('20261210' AS DATETIME)) END,
       CASE st.v WHEN 'Verified' THEN 'Transcript verified by admin.'
                 WHEN 'Rejected' THEN 'Transcript unclear, please upload again.'
                 ELSE NULL END
FROM Course c
CROSS APPLY (SELECT CHOOSE(c.course_id % 4 + 1, 'Verified', 'Verified', 'Pending', 'Rejected') AS v) st
ORDER BY c.course_id;

/* ---------- 12. Student_Course (student i enrolls in course i) ---------- */
INSERT INTO Student_Course (student_id, course_id, grade, preferred_language_id, selected_plan_type,
                            selected_duration_weeks, selected_classes_per_week, selected_total_classes)
SELECT c.course_id, c.course_id,
       CHOOSE(c.course_id % 4 + 1, 'A', 'B+', 'A-', 'B'),
       CASE c.course_id WHEN 1 THEN 2 WHEN 2 THEN 3 WHEN 3 THEN 2 WHEN 4 THEN 11
                        WHEN 5 THEN 6 WHEN 6 THEN 8 WHEN 7 THEN 4 ELSE NULL END,
       CASE WHEN c.course_id % 3 = 0 THEN 'Accelerated' ELSE 'Normal' END,
       CASE WHEN c.course_id % 3 = 0 THEN c.standard_duration_weeks / 2 ELSE c.standard_duration_weeks END,
       CASE WHEN c.course_id % 3 = 0 THEN c.standard_classes_per_week * 2 ELSE c.standard_classes_per_week END,
       c.total_standard_classes
FROM Course c ORDER BY c.course_id;

/* ---------- 13. Student_Course_Content ---------- */
INSERT INTO Student_Course_Content (student_id, course_id, title, file_name, file_path, description, uploaded_date)
SELECT c.course_id, c.course_id,
       c.course_title + ' - Lecture Notes',
       'course_' + CAST(c.course_id AS VARCHAR(10)) + '_notes.pdf',
       '/uploads/student_content/student_' + CAST(c.course_id AS VARCHAR(10)) + '/course_' + CAST(c.course_id AS VARCHAR(10)) + '_notes.pdf',
       'Week 1-4 lecture notes and practice questions for ' + c.course_title,
       DATEADD(DAY, c.course_id, CAST('20261101' AS DATETIME))
FROM Course c ORDER BY c.course_id;

/* ---------- 14. Feedback ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Feedback (student_id, tutor_id, course_id, rating, comment, feedback_date, feedback_by)
SELECT n.i, n.i, n.i,
       CHOOSE(n.i % 4 + 1, 5, 4, 5, 3),
       CHOOSE(n.i % 5 + 1,
              'Explains concepts clearly and is always punctual.',
              'Very patient and helpful during practice sessions.',
              'Good teaching style, examples were easy to follow.',
              'Classes were well organised and on time.',
              'Responsive to questions and gives useful assignments.'),
       DATEADD(DAY, -n.i, CAST('20261215' AS DATETIME)),
       CASE WHEN n.i % 2 = 1 THEN N'Student' ELSE N'Tutor' END
FROM n ORDER BY n.i;

/* ---------- 15. Tutor_Course_Rate (rate within admin min/max) ---------- */
INSERT INTO Tutor_Course_Rate (tutor_id, course_id, hourly_rate, admin_set_min_hourly_rate, admin_set_max_hourly_rate)
SELECT c.course_id, c.course_id,
       ROUND(c.admin_set_min_hourly_rate + (c.admin_set_max_hourly_rate - c.admin_set_min_hourly_rate) * 0.25 * (1 + c.course_id % 3), 0),
       c.admin_set_min_hourly_rate, c.admin_set_max_hourly_rate
FROM Course c ORDER BY c.course_id;

/* ---------- 16. Student_Course_Fee (rate x total classes, 1 hour per class) ---------- */
INSERT INTO Student_Course_Fee (student_id, tutor_id, course_id, total_fee, fee_responsibility)
SELECT sc.student_id, r.tutor_id, sc.course_id,
       r.hourly_rate * sc.selected_total_classes,
       s.fee_responsibility
FROM Student_Course sc
JOIN Tutor_Course_Rate r ON r.course_id = sc.course_id AND r.tutor_id = sc.student_id
JOIN Student s ON s.student_id = sc.student_id
ORDER BY sc.student_id;

/* ---------- 17. Payment ---------- */
INSERT INTO Payment (fee_id, amount, payment_type, payment_date, parent_status, tutor_status, remarks)
SELECT f.fee_id,
       CASE WHEN f.fee_id % 2 = 1 THEN f.total_fee ELSE CAST(f.total_fee * 0.5 AS DECIMAL(10,2)) END,
       CASE WHEN f.fee_id % 2 = 1 THEN 'Full' ELSE 'Partial' END,
       DATEADD(DAY, f.fee_id, CAST('20261105' AS DATETIME)),
       'Sent',
       CHOOSE(f.fee_id % 3 + 1, 'Received', 'Pending', 'NotReceived'),
       CASE WHEN f.fee_id % 2 = 1 THEN 'Full fee paid' ELSE 'First installment' END
FROM Student_Course_Fee f ORDER BY f.fee_id;

/* ---------- 18. Request_Group (current_request_id set after Request) ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Request_Group (student_id, course_id, created_date, status, current_request_id)
SELECT n.i, n.i, DATEADD(DAY, n.i - 1, CAST('20261001 10:00' AS DATETIME)), 'Accepted', NULL
FROM n ORDER BY n.i;

/* ---------- 19. Student_Friend ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Student_Friend (student_id, friend_student_id, status, requested_date, accepted_date)
SELECT n.i, n.i % 20 + 1, x.st,
       DATEADD(DAY, n.i, CAST('20261001' AS DATETIME)),
       CASE WHEN x.st = 'Accepted' THEN DATEADD(DAY, n.i + 1, CAST('20261001' AS DATETIME)) END
FROM n
CROSS APPLY (SELECT CHOOSE(n.i % 4 + 1, 'Accepted', 'Pending', 'Accepted', 'Rejected') AS st) x
ORDER BY n.i;

/* ---------- 20. LT_Room_Schedule ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO LT_Room_Schedule (lt_room_id, [day], [time], start_date, end_date, status)
SELECT n.i,
       CHOOSE(n.i % 6 + 1, 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'),
       CHOOSE(n.i % 4 + 1, '04:00 PM - 05:00 PM', '05:00 PM - 06:00 PM', '06:00 PM - 07:00 PM', '07:00 PM - 08:00 PM'),
       CAST('20261101' AS DATE), CAST('20270630' AS DATE),
       CASE WHEN n.i > 18 THEN 'Unavailable' ELSE 'Available' END
FROM n ORDER BY n.i;

/* ---------- 21. Tutor_Previous_Teacher ---------- */
INSERT INTO Tutor_Previous_Teacher (tutor_id, teacher_name, institute, course_id, study_year, description)
SELECT v.i, v.nm,
       CHOOSE(v.i % 5 + 1, 'FAST-NUCES Islamabad', 'COMSATS University Islamabad', 'NUST Islamabad',
                           'Air University Islamabad', 'UET Taxila'),
       v.i, 2016 + v.i % 6,
       'Studied ' + c.course_title + ' under ' + v.nm
FROM (VALUES
    (1,  'Dr. Muhammad Aslam'), (2,  'Dr. Saima Rashid'),   (3,  'Prof. Khalid Mehmood'), (4,  'Dr. Nadia Hameed'),
    (5,  'Dr. Tariq Javed'),    (6,  'Prof. Shazia Perveen'),(7,  'Dr. Waseem Akram'),    (8,  'Dr. Rubina Kausar'),
    (9,  'Prof. Naveed Anjum'), (10, 'Dr. Asma Gul'),        (11, 'Dr. Irfan Ullah'),     (12, 'Prof. Samina Kanwal'),
    (13, 'Dr. Zahid Hussain'),  (14, 'Dr. Faiza Iqbal'),     (15, 'Prof. Rashid Minhas'), (16, 'Dr. Amna Sohail'),
    (17, 'Dr. Junaid Iqbal'),   (18, 'Prof. Lubna Shah'),    (19, 'Dr. Shahid Mahmood'),  (20, 'Dr. Bushra Nazir')
) AS v(i, nm)
JOIN Course c ON c.course_id = v.i
ORDER BY v.i;

/* ---------- 22. Tutor_Course_Evidence ---------- */
INSERT INTO Tutor_Course_Evidence (tutor_id, course_id, evidence_type, file_name, file_path,
                                   verification_status, verified_by, verified_date, remarks)
SELECT tc.tutor_id, tc.course_id,
       CHOOSE(tc.tutor_id % 3 + 1, 'Transcript', 'Certificate', 'Other'),
       'tutor_' + CAST(tc.tutor_id AS VARCHAR(10)) + '_course_' + CAST(tc.course_id AS VARCHAR(10)) + '.pdf',
       '/uploads/tutor_evidence/tutor_' + CAST(tc.tutor_id AS VARCHAR(10)) + '_course_' + CAST(tc.course_id AS VARCHAR(10)) + '.pdf',
       tc.grade_verification_status, tc.verified_by, tc.verified_date, tc.verification_remarks
FROM Tutor_Course tc ORDER BY tc.tutor_id;

/* ---------- 23. Tutor_Course_Programming_Language ---------- */
-- Language ids: 1 C, 2 C++, 3 Java, 4 Python, 5 C#, 6 JavaScript, 7 PHP, 8 Dart, 9 Kotlin, 10 Swift, 11 SQL
INSERT INTO Tutor_Course_Programming_Language (tutor_id, course_id, language_id)
VALUES
(1,1,1), (1,1,2), (1,1,3),
(2,2,3), (2,2,5), (2,2,9),
(3,3,2), (3,3,3), (3,3,4),
(4,4,11),(4,4,4), (4,4,7),
(5,5,6), (5,5,7), (5,5,4),
(6,6,8), (6,6,9), (6,6,10);

-- two more rows to reach 20
INSERT INTO Tutor_Course_Programming_Language (tutor_id, course_id, language_id)
VALUES (7,7,4), (7,7,2);

/* ---------- 24. Study_Group ---------- */
INSERT INTO Study_Group (group_name, created_by_student_id, course_id, tutor_id, max_students, status, created_date)
SELECT c.course_title + ' Study Circle', c.course_id, c.course_id,
       CASE WHEN c.course_id % 2 = 0 THEN c.course_id ELSE NULL END,
       CHOOSE(c.course_id % 4 + 1, 4, 6, 8, 10),
       CHOOSE(c.course_id % 4 + 1, 'Open', 'Active', 'Full', 'Completed'),
       DATEADD(DAY, c.course_id, CAST('20261001' AS DATETIME))
FROM Course c ORDER BY c.course_id;

/* ---------- 25. Study_Group_Member ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Study_Group_Member (study_group_id, student_id, joined_date, status)
SELECT n.i, n.i, DATEADD(DAY, n.i, CAST('20261002' AS DATETIME)), 'Active'
FROM n ORDER BY n.i;

/* ---------- 26. Study_Group_Invitation ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Study_Group_Invitation (study_group_id, invited_student_id, invited_by_student_id, invitation_date, status)
SELECT n.i, n.i % 20 + 1, n.i, DATEADD(DAY, n.i, CAST('20261003' AS DATETIME)),
       CHOOSE(n.i % 3 + 1, 'Accepted', 'Pending', 'Rejected')
FROM n ORDER BY n.i;

/* ---------- 27. LT_Room_Booking (non-visiting tutors only: even tutor_id) ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO LT_Room_Booking (lt_room_id, tutor_id, course_id, study_group_id, [day], start_time, end_time, class_date, status)
SELECT ((n.i - 1) % 18) + 1,
       ((n.i + 1) / 2) * 2,
       ((n.i + 1) / 2) * 2,
       ((n.i + 1) / 2) * 2,
       DATENAME(WEEKDAY, d.cd), d.st, DATEADD(HOUR, 1, d.st), d.cd,
       CASE WHEN n.i % 7 = 0 THEN 'Cancelled' ELSE 'Completed' END
FROM n
CROSS APPLY (SELECT DATEADD(DAY, n.i, CAST('20261101' AS DATE)) AS cd,
                    CAST(CHOOSE(n.i % 4 + 1, '16:00', '17:00', '18:00', '19:00') AS TIME) AS st) d
ORDER BY n.i;

/* ---------- 28. Request ---------- */
WITH n AS (SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects)
INSERT INTO Request (student_id, tutor_id, course_id, request_date, Status, [Time], class_date, [day], request_type,
                     parent_request_id, learning_mode, learning_duration, learning_duration_unit,
                     request_group_id, tutor_sequence, response_deadline, study_group_id, original_class_date)
SELECT n.i, n.i, n.i, d.rd, 'Accepted',
       CHOOSE(n.i % 4 + 1, '04:00 PM - 05:00 PM', '05:00 PM - 06:00 PM', '06:00 PM - 07:00 PM', '07:00 PM - 08:00 PM'),
       d.cd, DATENAME(WEEKDAY, d.cd), 'Normal', NULL,
       CHOOSE(n.i % 2 + 1, 'FullTime', 'SpecificTime'),
       CHOOSE(n.i % 3 + 1, 2, 3, 4), 'Months',
       n.i, 1, DATEADD(DAY, 2, d.rd),
       CASE WHEN n.i % 4 = 0 THEN n.i ELSE NULL END,
       NULL
FROM n
CROSS APPLY (SELECT DATEADD(DAY, n.i - 1, CAST('20261001 10:00' AS DATETIME)) AS rd,
                    DATEADD(DAY, n.i, CAST('20261101' AS DATE)) AS cd) d
ORDER BY n.i;

UPDATE rg
SET rg.current_request_id = r.request_id
FROM Request_Group rg
JOIN Request r ON r.request_group_id = rg.request_group_id;

/* ---------- 29. Request_Slot ---------- */
INSERT INTO Request_Slot (request_id, [day], start_time, end_time)
SELECT r.request_id, r.[day], s.st, DATEADD(HOUR, 1, s.st)
FROM Request r
CROSS APPLY (SELECT CAST(CHOOSE(r.request_id % 4 + 1, '16:00', '17:00', '18:00', '19:00') AS TIME) AS st) s
ORDER BY r.request_id;

/* ---------- 30. Request_Course_Plan ---------- */
INSERT INTO Request_Course_Plan (request_group_id, original_duration_weeks, original_classes_per_week,
                                 requested_duration_weeks, requested_classes_per_week, total_classes, plan_type,
                                 start_date, target_end_date, status, tutor_remarks, approved_date,
                                 approved_by_tutor_id, class_duration_minutes)
SELECT rg.request_group_id,
       c.standard_duration_weeks, c.standard_classes_per_week,
       sc.selected_duration_weeks, sc.selected_classes_per_week, sc.selected_total_classes,
       sc.selected_plan_type,
       rq.class_date, DATEADD(WEEK, sc.selected_duration_weeks, rq.class_date),
       'Left',
       'Plan approved by tutor. Course later left by mutual settlement.',
       DATEADD(DAY, 1, rq.request_date),
       rq.tutor_id, 60
FROM Request_Group rg
JOIN Request rq ON rq.request_group_id = rg.request_group_id
JOIN Student_Course sc ON sc.student_id = rg.student_id AND sc.course_id = rg.course_id
JOIN Course c ON c.course_id = rg.course_id
ORDER BY rg.request_group_id;

/* ---------- 31. Course_Plan_Session ---------- */
INSERT INTO Course_Plan_Session (plan_id, class_number, week_number, class_date, start_time, end_time, status)
SELECT p.plan_id, 1, 1, p.start_date, s.st, DATEADD(HOUR, 1, s.st),
       CASE p.plan_id % 5 WHEN 0 THEN 'Missed' WHEN 4 THEN 'Cancelled' ELSE 'Completed' END
FROM Request_Course_Plan p
CROSS APPLY (SELECT CAST(CHOOSE(p.plan_id % 4 + 1, '16:00', '17:00', '18:00', '19:00') AS TIME) AS st) s
ORDER BY p.plan_id;

/* ---------- 32. Course_Leave_Settlement ---------- */
INSERT INTO Course_Leave_Settlement (request_group_id, fee_id, student_id, tutor_id, course_id, initiated_by_user_id,
                                     initiated_by_role, completed_class_count, completed_hours, hourly_rate,
                                     payable_amount, created_date)
SELECT rg.request_group_id, f.fee_id, rg.student_id, f.tutor_id, rg.course_id,
       CASE WHEN rg.student_id % 2 = 0 THEN s.user_id ELSE t.user_id END,
       CASE WHEN rg.student_id % 2 = 0 THEN 'Student' ELSE 'Tutor' END,
       x.cnt,
       CAST(x.cnt * p.class_duration_minutes / 60.0 AS DECIMAL(10,2)),
       tr.hourly_rate,
       CAST(x.cnt * p.class_duration_minutes / 60.0 * tr.hourly_rate AS DECIMAL(10,2)),
       CAST(DATEADD(HOUR, rg.request_group_id, CAST('20261205 12:00' AS DATETIME)) AS DATETIME2(0))
FROM Request_Group rg
JOIN Request_Course_Plan p ON p.request_group_id = rg.request_group_id
JOIN Student_Course_Fee f ON f.student_id = rg.student_id AND f.course_id = rg.course_id
JOIN Tutor_Course_Rate tr ON tr.tutor_id = f.tutor_id AND tr.course_id = f.course_id
JOIN Student s ON s.student_id = rg.student_id
JOIN Tutor t ON t.tutor_id = f.tutor_id
CROSS APPLY (SELECT COUNT(*) AS cnt FROM Course_Plan_Session cs
             WHERE cs.plan_id = p.plan_id AND cs.status = 'Completed') x
ORDER BY rg.request_group_id;

COMMIT TRANSACTION;

/* ---------- Verification: row count per table ---------- */
SELECT t.name AS table_name, SUM(p.rows) AS row_count
FROM sys.tables t
JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0, 1)
GROUP BY t.name
ORDER BY t.name;

SELECT teaching_mode, COUNT(*) AS tutors FROM Tutor GROUP BY teaching_mode;
GO

SET NOEXEC OFF;
GO