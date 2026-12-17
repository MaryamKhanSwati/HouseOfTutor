Create Database HouseofTutorDb
use HouseofTutorDb

CREATE TABLE Users (
    user_id INT PRIMARY KEY IDENTITY(1,1),
    full_name VARCHAR(100),
    email VARCHAR(100) UNIQUE,
    phone VARCHAR(20),
    cnic VARCHAR(20),
    password VARCHAR(100),
    role VARCHAR(20) CHECK (role IN ('Student', 'Tutor', 'Admin','Parent'))
);

CREATE TABLE Tutor (
    tutor_id INT PRIMARY KEY IDENTITY(1,1),
    user_id INT,
    qualification VARCHAR(100),
    experience INT,
    location VARCHAR(Max),
    radius INT,
    status VARCHAR(20),
    Latitude FLOAT, 
    Longitude FLOAT,
    teaching_mode VARCHAR(20) NULL,
    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);

CREATE TABLE Student (
    student_id INT PRIMARY KEY IDENTITY(1,1),
    user_id INT,
    status VARCHAR(20),
    location VARCHAR(Max),
    Latitude FLOAT, 
    Longitude FLOAT,
    Father_Cnic VARCHAR(20),
    fee_responsibility VARCHAR(20) NULL,
    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);

CREATE TABLE Course (
    course_id INT PRIMARY KEY IDENTITY(1,1),
    course_title VARCHAR(100) NOT NULL,
    admin_set_min_hourly_rate DECIMAL(10,2),
    admin_set_max_hourly_rate DECIMAL(10,2),
    has_lab_component BIT NOT NULL
        CONSTRAINT DF_Course_HasLab DEFAULT 0,
    -- Duration set by Admin
    standard_duration_weeks INT NOT NULL,
    -- Classes per week set by Admin
    standard_classes_per_week INT NOT NULL,
    -- Automatically calculates total classes
    total_standard_classes AS
    (
        standard_duration_weeks * standard_classes_per_week
    ) PERSISTED,
    CONSTRAINT CK_Course_Duration
        CHECK (standard_duration_weeks > 0),
    CONSTRAINT CK_Course_ClassesPerWeek
        CHECK (standard_classes_per_week > 0),
    CONSTRAINT CK_Course_HourlyRate
        CHECK (
            admin_set_min_hourly_rate IS NULL
            OR admin_set_max_hourly_rate IS NULL
            OR admin_set_min_hourly_rate <= admin_set_max_hourly_rate
        )
);

CREATE TABLE Schedule (
    schedule_id INT PRIMARY KEY IDENTITY(1,1),
    tutor_id INT,
    day VARCHAR(20),
    time VARCHAR(100),
    start_date DATE,
    end_date DATE,
    Type varchar(50),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id)
);

CREATE TABLE Student_Schedule (
    schedule_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT,
    day VARCHAR(20),
    time VARCHAR(100),
    start_date DATE,
    end_date DATE,
    Type varchar(50),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
);

CREATE TABLE Tutor_Course (
    tutor_id INT,
    course_id INT,
    grade VARCHAR(10),
    is_completed BIT NOT NULL DEFAULT 0,
    completed_date DATETIME NULL,
    institute VARCHAR(150) NULL,
    lab_completed BIT NULL,
    grade_verification_status VARCHAR(20) NOT NULL CONSTRAINT DF_TutorCourse_Verification DEFAULT 'Pending',
    verified_by INT NULL,
    verified_date DATETIME NULL,
    verification_remarks VARCHAR(500) NULL,
    CHECK ( grade_verification_status IN ('Pending', 'Verified', 'Rejected')),
    FOREIGN KEY (verified_by) REFERENCES Users(user_id),
    PRIMARY KEY (tutor_id, course_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);

CREATE TABLE Student_Course (
    student_id INT,
    course_id INT,
    grade VARCHAR(10), 
    preferred_language_id INT NULL,
    FOREIGN KEY (preferred_language_id) REFERENCES Programming_Language(language_id),
    selected_plan_type VARCHAR(20) NULL,
    selected_duration_weeks INT NULL,
    selected_classes_per_week INT NULL,
    selected_total_classes INT NULL,
    PRIMARY KEY (student_id, course_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);

CREATE TABLE Request (
    request_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT,
    tutor_id INT,
    course_id INT,
    request_date DATETIME DEFAULT GETDATE(),
    Status Varchar(50),
    Time VARCHAR(100),
    class_date DATE,
    day VARCHAR(20),
    request_type VARCHAR(50), -- Normal / Reschedule / Preschedule
    parent_request_id INT NULL, --Original class reference
    learning_mode VARCHAR(20),      -- FullTime / SpecificTime
    learning_duration INT NULL,     -- e.g. 2
    learning_duration_unit VARCHAR(20) NULL, -- Days / Weeks / Months
    request_group_id INT NULL,
    tutor_sequence INT NULL,
    response_deadline DATETIME NULL,
    study_group_id INT NULL,
    original_class_date DATE NULL,
    FOREIGN KEY(request_group_id) REFERENCES Request_Group(request_group_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id)
);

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

--Student Total Fee per Course,,,,And I think When Tutor mark Course Done Insert Total Fee in this Table 
CREATE TABLE Student_Course_Fee
(
    fee_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT NOT NULL,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    total_fee DECIMAL(10,2) NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),
    fee_responsibility VARCHAR(20) NOT NULL DEFAULT 'Parent',
    FOREIGN KEY(student_id) REFERENCES Student(student_id),
    FOREIGN KEY(tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY(course_id) REFERENCES Course(course_id),
    UNIQUE(student_id, tutor_id, course_id)
);

CREATE TABLE Payment
(
    payment_id INT PRIMARY KEY IDENTITY(1,1),
    fee_id INT,
    amount DECIMAL(10,2),
    payment_type VARCHAR(20),   -- Full / Partial
    payment_date DATETIME DEFAULT GETDATE(),
    parent_status VARCHAR(20),  -- Sent
    tutor_status VARCHAR(20),   -- Pending / Received / NotReceived
    remarks VARCHAR(200),
    FOREIGN KEY(fee_id) REFERENCES Student_Course_Fee(fee_id)
);

CREATE TABLE Request_Group
(
    request_group_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(30) NOT NULL,
    -- Searching / Accepted / Rejected / Expired / Cancelled
    current_request_id INT NULL,
    FOREIGN KEY(student_id) REFERENCES Student(student_id),
    FOREIGN KEY(course_id) REFERENCES Course(course_id)
);

CREATE TABLE Student_Course_Content
(
    content_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    title VARCHAR(150) NOT NULL,
    file_name VARCHAR(255),
    file_path VARCHAR(500),
    description VARCHAR(500),
    uploaded_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY(student_id) REFERENCES Student(student_id),
    FOREIGN KEY(course_id) REFERENCES Course(course_id)
);

CREATE TABLE LT_Room
(
    lt_room_id INT PRIMARY KEY IDENTITY(1,1),
    room_name VARCHAR(50) NOT NULL UNIQUE,
    capacity INT NOT NULL DEFAULT 3,
    status VARCHAR(20) NOT NULL DEFAULT 'Active'
        CHECK (status IN ('Active', 'Inactive')),
    created_date DATETIME DEFAULT GETDATE()
);

CREATE TABLE LT_Room_Schedule
(
    lt_schedule_id INT PRIMARY KEY IDENTITY(1,1),
    lt_room_id INT NOT NULL,
    day VARCHAR(20) NOT NULL,
    time VARCHAR(100) NOT NULL,
    start_date DATE NULL,
    end_date DATE NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Available'
        CHECK (status IN ('Available', 'Unavailable')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (lt_room_id)
        REFERENCES LT_Room(lt_room_id)
);

CREATE TABLE LT_Room_Booking
(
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
        CHECK (status IN
        ('Booked', 'Cancelled', 'Completed')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (lt_room_id)
        REFERENCES LT_Room(lt_room_id),
    FOREIGN KEY (tutor_id)
        REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id)
        REFERENCES Course(course_id),
    FOREIGN KEY (study_group_id)
        REFERENCES Study_Group(study_group_id),
    CHECK (start_time < end_time)
);

CREATE TABLE Student_Friend
(
    friendship_id INT PRIMARY KEY IDENTITY(1,1),
    student_id INT NOT NULL,
    friend_student_id INT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (status IN
        ('Pending', 'Accepted', 'Rejected', 'Blocked')),
    requested_date DATETIME DEFAULT GETDATE(),
    accepted_date DATETIME NULL,
    FOREIGN KEY (student_id)
        REFERENCES Student(student_id),
    FOREIGN KEY (friend_student_id)
        REFERENCES Student(student_id),
    CHECK (student_id <> friend_student_id)
);

CREATE TABLE Study_Group
(
    study_group_id INT PRIMARY KEY IDENTITY(1,1),
    group_name VARCHAR(100) NOT NULL,
    created_by_student_id INT NOT NULL,
    course_id INT NOT NULL,
    tutor_id INT NULL,
    max_students INT NOT NULL DEFAULT 10,
    status VARCHAR(20) NOT NULL DEFAULT 'Open'
        CHECK (status IN
        ('Open', 'Full', 'Active', 'Completed', 'Cancelled')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (created_by_student_id)
        REFERENCES Student(student_id),
    FOREIGN KEY (course_id)
        REFERENCES Course(course_id),
    FOREIGN KEY (tutor_id)
        REFERENCES Tutor(tutor_id),
    CHECK (max_students <= 10)
);

CREATE TABLE Study_Group_Member
(
    group_member_id INT PRIMARY KEY IDENTITY(1,1),
    study_group_id INT NOT NULL,
    student_id INT NOT NULL,
    joined_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(20) NOT NULL DEFAULT 'Active'
        CHECK (status IN
        ('Active', 'Left', 'Removed')),
    FOREIGN KEY (study_group_id)
        REFERENCES Study_Group(study_group_id),
    FOREIGN KEY (student_id)
        REFERENCES Student(student_id),
    UNIQUE(study_group_id, student_id)
);

--New
CREATE TABLE Study_Group_Invitation
(
    invitation_id INT PRIMARY KEY IDENTITY(1,1),
    study_group_id INT NOT NULL,
    invited_student_id INT NOT NULL,
    invited_by_student_id INT NOT NULL,
    invitation_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (status IN ('Pending', 'Accepted', 'Rejected')),
    FOREIGN KEY (study_group_id)
        REFERENCES Study_Group(study_group_id),
    FOREIGN KEY (invited_student_id)
        REFERENCES Student(student_id),
    FOREIGN KEY (invited_by_student_id)
        REFERENCES Student(student_id)
);

CREATE TABLE Tutor_Previous_Teacher
(
    previous_teacher_id INT PRIMARY KEY IDENTITY(1,1),
    tutor_id INT NOT NULL,
    teacher_name VARCHAR(150) NOT NULL,
    institute VARCHAR(150) NOT NULL,
    course_id INT NULL,
    study_year INT NULL,
    description VARCHAR(500) NULL,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (tutor_id)
        REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id)
        REFERENCES Course(course_id)
);

CREATE TABLE Tutor_Course_Evidence
(
    evidence_id INT PRIMARY KEY IDENTITY(1,1),
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    evidence_type VARCHAR(30) NOT NULL,
    file_name VARCHAR(255) NOT NULL,
    file_path VARCHAR(500) NOT NULL,
    uploaded_date DATETIME DEFAULT GETDATE(),
    verification_status VARCHAR(20)
        NOT NULL DEFAULT 'Pending',
    verified_by INT NULL,
    verified_date DATETIME NULL,
    remarks VARCHAR(500) NULL,
    FOREIGN KEY (tutor_id, course_id)
        REFERENCES Tutor_Course(tutor_id, course_id),
    FOREIGN KEY (verified_by)
        REFERENCES Users(user_id),
    CHECK (
        evidence_type IN
        ('Transcript', 'Certificate', 'Other')
    ),
    CHECK (
        verification_status IN
        ('Pending', 'Verified', 'Rejected')
    )
);

CREATE TABLE Request_Course_Plan
(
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
    FOREIGN KEY (approved_by_tutor_id)REFERENCES Tutor(tutor_id),
    FOREIGN KEY (request_group_id)
        REFERENCES Request_Group(request_group_id),
    CHECK (original_duration_weeks > 0),
    CHECK (original_classes_per_week > 0),
    CHECK (requested_duration_weeks > 0),
    CHECK (requested_classes_per_week > 0),
    CHECK (total_classes > 0),
    CHECK (
        plan_type IN ('Normal', 'Accelerated')
    ),
    CHECK (
        status IN
        ('Pending', 'Approved', 'Rejected', 'Active', 'Completed')
    )
);

CREATE TABLE Course_Plan_Session
(
    session_id INT PRIMARY KEY IDENTITY(1,1),
    plan_id INT NOT NULL,
    class_number INT NOT NULL,
    week_number INT NOT NULL,
    class_date DATE NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Scheduled',
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (plan_id)
        REFERENCES Request_Course_Plan(plan_id),
    CHECK (status IN
    ('Scheduled', 'Completed', 'Cancelled', 'Missed')),
    CHECK (start_time < end_time),
    UNIQUE(plan_id, class_number)
);

CREATE TABLE Programming_Language
(
    language_id INT PRIMARY KEY IDENTITY(1,1),
    language_name VARCHAR(100) NOT NULL UNIQUE,
    status BIT NOT NULL DEFAULT 1
);

CREATE TABLE Tutor_Course_Programming_Language
(
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    language_id INT NOT NULL,
    PRIMARY KEY
    (tutor_id, course_id, language_id),
    FOREIGN KEY (tutor_id, course_id)
        REFERENCES Tutor_Course(tutor_id, course_id),
    FOREIGN KEY (language_id)
        REFERENCES Programming_Language(language_id)
);

CREATE TABLE Course_Code
(
    course_code_id INT PRIMARY KEY IDENTITY(1,1),
    course_id INT NOT NULL,
    institute VARCHAR(150) NOT NULL,
    course_code VARCHAR(50) NOT NULL,
    program VARCHAR(100) NULL,
    description VARCHAR(500) NULL,
    FOREIGN KEY (course_id)
        REFERENCES Course(course_id),
    CONSTRAINT UQ_Course_Code
        UNIQUE (institute, course_code, program)
);

CREATE TABLE Request_Slot
(
    request_slot_id INT PRIMARY KEY IDENTITY(1,1),
    request_id INT NOT NULL,
    day VARCHAR(20) NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (request_id)
        REFERENCES Request(request_id),
    CHECK (start_time < end_time)
);

-- ==========================================
-- 11. USEFUL SEARCH INDEXES
-- ==========================================

CREATE INDEX IX_PreviousTeacher_Name
ON Tutor_Previous_Teacher(teacher_name);

CREATE INDEX IX_CourseCode_Code
ON Course_Code(course_code);

CREATE INDEX IX_CourseEvidence_Status
ON Tutor_Course_Evidence(verification_status);

CREATE INDEX IX_TutorCourse_Verification
ON Tutor_Course(grade_verification_status);

INSERT INTO Programming_Language (language_name)VALUES
('C'), ('C++'),('Java'),('Python'),('JavaScript'),('PHP'),('C#'),('Dart'),('Kotlin'),('Swift'),('SQL'),
('TypeScript'),('Go (Golang)'),('Rust'),('Ruby'),('R'),('MATLAB'),('Scala'),('Perl'),('Assembly Language'),
('Visual Basic .NET'),('Objective-C'),('Solidity'),('Julia'),('Haskell'),('Lua'),('COBOL'),('Fortran'),('Prolog'),
('Scratch'),('HTML'),('CSS'),('Verilog');

INSERT INTO Users(full_name,email,phone,cnic,password,role)VALUES(
    'Admin',
    'admin@gmail.com',
    '03001234567',
    '12345-1234567-1',
    '123',
    'Admin'
);

ALTER TABLE Course
ADD
    is_programming BIT NOT NULL
        CONSTRAINT DF_Course_IsProgramming DEFAULT 0,

    programming_language VARCHAR(100) NULL;


    --changing Tutor table
ALTER TABLE Tutor
ADD
    unblock_request_status VARCHAR(20) NULL,
    unblock_request_reason VARCHAR(1000) NULL,
    unblock_requested_at DATETIME NULL,
    unblock_admin_remarks VARCHAR(1000) NULL,
    unblock_reviewed_at DATETIME NULL,
    unblock_reviewed_by INT NULL;

ALTER TABLE Tutor
ADD CONSTRAINT FK_Tutor_UnblockReviewedBy
FOREIGN KEY (unblock_reviewed_by)
REFERENCES Users(user_id);

ALTER TABLE Tutor
ADD CONSTRAINT CK_Tutor_UnblockRequestStatus
CHECK (
    unblock_request_status IS NULL
    OR unblock_request_status IN ('Pending', 'Approved', 'Rejected')
);

--changing student table

ALTER TABLE Student
ADD
    unblock_request_status VARCHAR(20) NULL,
    unblock_request_reason VARCHAR(1000) NULL,
    unblock_requested_at DATETIME NULL,
    unblock_admin_remarks VARCHAR(1000) NULL,
    unblock_reviewed_at DATETIME NULL,
    unblock_reviewed_by INT NULL;

-- Admin user who reviews the request
ALTER TABLE Student
ADD CONSTRAINT FK_Student_UnblockReviewedBy
FOREIGN KEY (unblock_reviewed_by)
REFERENCES Users(user_id);

-- Only allow valid request statuses
ALTER TABLE Student
ADD CONSTRAINT CK_Student_UnblockRequestStatus
CHECK (
    unblock_request_status IS NULL
    OR unblock_request_status IN ('Pending', 'Approved', 'Rejected')
);


--1040 and 2031
Update Tutor set Latitude= 33.6433 where user_id=2043
Update Student set Longitude=73.0602 where user_id=2048
Select * from Users
Select * from Student
Select * from Tutor
Select * from Course
Select * from Schedule
Select * from Student_Schedule
Select * from Student_Course
Select * from Student_Course_Content
Select * from Tutor_Course
Select * from Tutor_Course_Rate
Select * from Student_Course_Fee
Select * from Student_Schedule
Select * from Request
Select * from Request_Group
Select * from Request_Course_Plan
Select * from Student_Course_Fee
Select * from Payment
Select * from LT_Room
Select * from LT_Room_Schedule
Select * from Student_Friend
Select * from Study_Group_Invitation

Select * from Request where course_id=3 and tutor_id=1018 and student_id=1034
update Request set class_date='2026-12-04' where course_id=3 and tutor_id=1018 and student_id=1034
Select * from Request where request_id=5326
Select * from Request where request_id=5236
Select * from Request where tutor_id=1018 and course_id=1
Select * from Student_Schedule where student_id=1034
Select * from Schedule where tutor_id=1018

Update Request set class_date='2026-12-04' where request_id=5236
Update Tutor_Course set is_completed=0 where course_id=1
Update Request set class_date='2026-11-29' where request_id=3028
Update Request set class_date='2026-11-29' where request_id=5216
UPDATE Tutor_Course SET grade_verification_status='Verified'
DELETE FROM Request WHERE request_id >= 5256;

Delete from Users where user_id=2039
Delete from Tutor where user_id=2039
Delete Request where request_id=5200
Delete Request_Group where request_group_id=1019
Delete Request_Course_Plan where request_group_id=1019
Delete Request_Group where request_group_id=1007
Delete Request_Group where request_group_id=1013
Delete Request_Course_Plan where request_group_id=1013
Delete Request where request_group_id=1013
Delete Request where request_id=5118
Delete Request where course_id=7
Delete Request where tutor_id=2 and student_id=2
Delete Student_Course_Fee where fee_id=7

update Request set Status='Accepted'where request_id=5216
update Request set status='Complete' where course_id=6
update Request set status='Pending' where request_id=5121
update Request set status='Pending' where request_id=5122

Delete Request where request_id in (5123,5124,5125,5126,5127,5128,5129,5130,5131,5132,5133,5134,5135,5136,5137,5138,5139,5140,5141,5142,5143,5144,5145,5146,5147,5148,5149,5150,5151,5152)
update Tutor_Course set is_completed=0 where course_id=6

update Request_Group set status='Searching' where request_group_id=1010
update Request set status='Pending' where request_id=5116
update Request set status='Accepted' where request_id=5250

update Request set Status='Accepted' where request_id=4048
update Student_Friend set status='Pending' where friendship_id=1
Update Payment set tutor_status='Pending' where fee_id=5
Update Payment set tutor_status='Received' where fee_id=5
update Student set fee_responsibility='ByMe' where user_id=7
Update Student set Father_Cnic='6856886422468' where user_id=1031
update Student set fee_responsibility='ByParent' where student_id>=1 and student_id<=30
update Student set fee_responsibility='ByMe' where user_id=1031
update Course set admin_set_max_hourly_rate=3000 where course_title='Computer Science'
update Course set admin_set_min_hourly_rate=1000 where course_title='Computer Science'
update Course set admin_set_max_hourly_rate=3000 where course_id<=11
update Course set admin_set_min_hourly_rate=1000 where course_id<=11
update Tutor_Course set institute='FAST' where grade!='A'
update Tutor_Course set institute='BIIT' where grade='A'
update Request set class_date='2026-09-13' where request_id=3042
update Request set Status='Accepted' where request_id=3042
update Tutor set teaching_mode='Visiting' where user_id=6
update Tutor set teaching_mode='Visiting' where user_id=2
update Tutor set status='Approved' where user_id=2
update Tutor set radius=3 where tutor_id=1011
update student set Latitude='33.6844' where student_id=1030
update student set Longitude='73.0479' where student_id=1030
update Request_Course_Plan set Status='Completed' where request_group_id=1015
delete Request where request_id=4048
Delete Request where class_date='2026-11-20'
Select * from Request where class_date='2026-11-20'
Update Request set Time='2:00-3:00 pm' where request_id=3048
Update Request set Time='2:00-3:00 pm' where request_id=3049
Update Request set Time='11:00-12:00 pm' where request_id=4048
Update Request set Time='12:00-1:00 pm' where request_id in (3036,3039,3040,3041)
Update Request set Time='10:00-11:00 am' where request_id in (3037,3038)

SELECT
    course_id,
    course_title,
    standard_duration_weeks,
    standard_classes_per_week
FROM Course
ORDER BY course_id;

UPDATE Course
SET
    standard_duration_weeks = 16,
    standard_classes_per_week = 1
WHERE course_id In (2,3,4,5,6,8,9,10,11,12,17,18);

SELECT
    t.tutor_id,
    t.user_id,
    u.full_name,
    t.Status,
    t.teaching_mode,
    t.Latitude,
    t.Longitude,
    t.Radius
FROM Tutor t
JOIN Users u ON t.user_id = u.user_id
ORDER BY t.tutor_id DESC;

SELECT
    tc.tutor_id,
    tc.course_id,
    tc.Institute,
    tc.Grade
FROM Tutor_Course tc
ORDER BY tc.tutor_id DESC;

SELECT
    tutor_id,
    course_id,
    hourly_rate
FROM Tutor_Course_Rate
ORDER BY tutor_id DESC;

SELECT
    tutor_id,
    DAY,
    Time
FROM Schedule
ORDER BY tutor_id DESC;

SELECT
    student_id,
    Day,
    Time
FROM Student_Schedule
ORDER BY student_id DESC;

SELECT
    request_id,
    tutor_id,
    student_id,
    course_id,
    Status,
    request_type,
    Day,
    Time,
    class_date
FROM Request
WHERE Status = 'Accepted'
ORDER BY tutor_id;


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
