-- STEP 1: CREATE DATABASE
CREATE DATABASE HouseofTutorDb;
GO

-- STEP 2: SELECT DATABASE
USE HouseofTutorDb;
GO

/* ==========================================================
   STEP 3: INDEPENDENT TABLES
   These tables do not depend on other project tables.
   ========================================================== */

-- 1. Users: stores login and common account information.
CREATE TABLE Users
(
    user_id INT IDENTITY(1,1) PRIMARY KEY,
    full_name VARCHAR(100),
    email VARCHAR(100) UNIQUE,
    phone VARCHAR(20),
    cnic VARCHAR(20),
    password VARCHAR(100),
    role VARCHAR(20) CHECK (role IN ('Student','Tutor','Admin','Parent')),
    account_status VARCHAR(20) NOT NULL DEFAULT 'Active'
        CHECK (account_status IN ('Pending','Active','Blocked','Rejected')),
    account_status_changed_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()
);
GO

-- 2. Programming_Language: stores programming language names.
CREATE TABLE Programming_Language
(
    language_id INT IDENTITY(1,1) PRIMARY KEY,
    language_name VARCHAR(100) NOT NULL UNIQUE,
    status BIT NOT NULL DEFAULT 1
);
GO

-- 3. Course: stores courses and their standard fee/plan details.
CREATE TABLE Course
(
    course_id INT IDENTITY(1,1) PRIMARY KEY,
    course_title VARCHAR(100) NOT NULL,
    admin_set_min_hourly_rate DECIMAL(10,2),
    admin_set_max_hourly_rate DECIMAL(10,2),
    has_lab_component BIT NOT NULL DEFAULT 0,
    standard_duration_weeks INT NOT NULL,
    standard_classes_per_week INT NOT NULL,
    total_standard_classes AS (standard_duration_weeks * standard_classes_per_week),
    is_programming BIT NOT NULL DEFAULT 0,
    programming_language VARCHAR(100),
    CHECK (standard_duration_weeks > 0),
    CHECK (standard_classes_per_week > 0),
    CHECK (admin_set_min_hourly_rate IS NULL OR admin_set_max_hourly_rate IS NULL
           OR admin_set_min_hourly_rate <= admin_set_max_hourly_rate)
);
GO

-- 4. LT_Room: stores learning/teaching rooms.
CREATE TABLE LT_Room
(
    lt_room_id INT IDENTITY(1,1) PRIMARY KEY,
    room_name VARCHAR(50) NOT NULL UNIQUE,
    capacity INT NOT NULL DEFAULT 3,
    status VARCHAR(20) NOT NULL DEFAULT 'Active'
        CHECK (status IN ('Active','Inactive')),
    created_date DATETIME DEFAULT GETDATE()
);
GO

/* ==========================================================
   STEP 4: TABLES THAT DEPEND ON USERS OR COURSE
   ========================================================== */

-- 5. Tutor: each tutor account is linked with a Users record.
CREATE TABLE Tutor
(
    tutor_id INT IDENTITY(1,1) PRIMARY KEY,
    user_id INT,
    qualification VARCHAR(100),
    experience INT,
    location VARCHAR(MAX),
    radius INT,
    status VARCHAR(20),
    Latitude FLOAT,
    Longitude FLOAT,
    teaching_mode VARCHAR(20),
    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);
GO

-- 6. Student: each student account is linked with a Users record.
CREATE TABLE Student
(
    student_id INT IDENTITY(1,1) PRIMARY KEY,
    user_id INT,
    status VARCHAR(20),
    location VARCHAR(MAX),
    Latitude FLOAT,
    Longitude FLOAT,
    Father_Cnic VARCHAR(20),
    fee_responsibility VARCHAR(20),
    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);
GO

-- 7. Course_Code: course codes offered by institutes.
CREATE TABLE Course_Code
(
    course_code_id INT IDENTITY(1,1) PRIMARY KEY,
    course_id INT NOT NULL,
    institute VARCHAR(150) NOT NULL,
    course_code VARCHAR(50) NOT NULL,
    program VARCHAR(100),
    description VARCHAR(500),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    UNIQUE (institute, course_code, program)
);
GO

-- 8. Account_Restore_Request: blocked users can request account restoration.
CREATE TABLE Account_Restore_Request
(
    restore_request_id INT IDENTITY(1,1) PRIMARY KEY,
    user_id INT NOT NULL,
    request_message NVARCHAR(1000),
    request_status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (request_status IN ('Pending','Approved','Rejected')),
    requested_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    reviewed_by_user_id INT,
    reviewed_at DATETIME2(0),
    admin_remarks NVARCHAR(1000),
    FOREIGN KEY (user_id) REFERENCES Users(user_id),
    FOREIGN KEY (reviewed_by_user_id) REFERENCES Users(user_id)
);
GO

-- 9. Parent_Student: connects a parent account with a student.
CREATE TABLE Parent_Student
(
    parent_student_id INT IDENTITY(1,1) PRIMARY KEY,
    parent_user_id INT NOT NULL,
    student_id INT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Active'
        CHECK (status IN ('Active','Inactive')),
    created_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    FOREIGN KEY (parent_user_id) REFERENCES Users(user_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    UNIQUE (parent_user_id, student_id)
);
GO

/* ==========================================================
   STEP 5: SCHEDULES AND COURSE ENROLLMENT TABLES
   ========================================================== */

-- 10. Schedule: tutor's available days and times.
CREATE TABLE Schedule
(
    schedule_id INT IDENTITY(1,1) PRIMARY KEY,
    tutor_id INT,
    day VARCHAR(20),
    time VARCHAR(100),
    start_date DATE,
    end_date DATE,
    Type VARCHAR(50),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id)
);
GO

-- 11. Student_Schedule: student's available days and times.
CREATE TABLE Student_Schedule
(
    schedule_id INT IDENTITY(1,1) PRIMARY KEY,
    student_id INT,
    day VARCHAR(20),
    time VARCHAR(100),
    start_date DATE,
    end_date DATE,
    Type VARCHAR(50),
    FOREIGN KEY (student_id) REFERENCES Student(student_id)
);
GO

-- 12. Tutor_Course: courses taught by tutors and grade verification.
CREATE TABLE Tutor_Course
(
    tutor_id INT,
    course_id INT,
    grade VARCHAR(10),
    is_completed BIT NOT NULL DEFAULT 0,
    completed_date DATETIME,
    institute VARCHAR(150),
    lab_completed BIT,
    grade_verification_status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (grade_verification_status IN ('Pending','Verified','Rejected')),
    verified_by INT,
    verified_date DATETIME,
    verification_remarks VARCHAR(500),
    PRIMARY KEY (tutor_id, course_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (verified_by) REFERENCES Users(user_id)
);
GO

-- 13. Student_Course: courses selected by students.
CREATE TABLE Student_Course
(
    student_id INT,
    course_id INT,
    grade VARCHAR(10),
    preferred_language_id INT,
    selected_plan_type VARCHAR(20),
    selected_duration_weeks INT,
    selected_classes_per_week INT,
    selected_total_classes INT,
    PRIMARY KEY (student_id, course_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (preferred_language_id) REFERENCES Programming_Language(language_id)
);
GO

-- 14. Student_Course_Content: files uploaded by students for a course.
CREATE TABLE Student_Course_Content
(
    content_id INT IDENTITY(1,1) PRIMARY KEY,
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

-- 15. Tutor_Previous_Teacher: previous teachers/instructors of a tutor.
CREATE TABLE Tutor_Previous_Teacher
(
    previous_teacher_id INT IDENTITY(1,1) PRIMARY KEY,
    tutor_id INT NOT NULL,
    teacher_name VARCHAR(150) NOT NULL,
    institute VARCHAR(150) NOT NULL,
    course_id INT,
    study_year INT,
    description VARCHAR(500),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 16. Tutor_Course_Evidence: transcript/certificate files for tutor courses.
CREATE TABLE Tutor_Course_Evidence
(
    evidence_id INT IDENTITY(1,1) PRIMARY KEY,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    evidence_type VARCHAR(30) NOT NULL
        CHECK (evidence_type IN ('Transcript','Certificate','Other')),
    file_name VARCHAR(255) NOT NULL,
    file_path VARCHAR(500) NOT NULL,
    uploaded_date DATETIME DEFAULT GETDATE(),
    verification_status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (verification_status IN ('Pending','Verified','Rejected')),
    verified_by INT,
    verified_date DATETIME,
    remarks VARCHAR(500),
    FOREIGN KEY (tutor_id, course_id) REFERENCES Tutor_Course(tutor_id, course_id),
    FOREIGN KEY (verified_by) REFERENCES Users(user_id)
);
GO

-- 17. Tutor_Course_Programming_Language: languages a tutor can teach for a course.
CREATE TABLE Tutor_Course_Programming_Language
(
    tutor_id INT,
    course_id INT,
    language_id INT,
    PRIMARY KEY (tutor_id, course_id, language_id),
    FOREIGN KEY (tutor_id, course_id) REFERENCES Tutor_Course(tutor_id, course_id),
    FOREIGN KEY (language_id) REFERENCES Programming_Language(language_id)
);
GO

/* ==========================================================
   STEP 6: FEEDBACK AND PAYMENT TABLES
   ========================================================== */

-- 18. Feedback: ratings and comments between students and tutors.
CREATE TABLE Feedback
(
    feedback_id INT IDENTITY(1,1) PRIMARY KEY,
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

-- 19. Tutor_Course_Rate: tutor's hourly fee for a course.
CREATE TABLE Tutor_Course_Rate
(
    rate_id INT IDENTITY(1,1) PRIMARY KEY,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    hourly_rate DECIMAL(10,2) NOT NULL,
    admin_set_min_hourly_rate DECIMAL(10,2),
    admin_set_max_hourly_rate DECIMAL(10,2),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 20. Student_Course_Fee: total fee agreed for a student/tutor/course.
CREATE TABLE Student_Course_Fee
(
    fee_id INT IDENTITY(1,1) PRIMARY KEY,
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

-- 21. Tutor_Payment_Account: bank/mobile wallet details of a tutor.
CREATE TABLE Tutor_Payment_Account
(
    account_id INT IDENTITY(1,1) PRIMARY KEY,
    tutor_id INT NOT NULL,
    bank_name VARCHAR(100) NOT NULL,
    account_holder_name VARCHAR(150) NOT NULL,
    account_number VARCHAR(50) NOT NULL,
    account_type VARCHAR(20) NOT NULL DEFAULT 'Bank'
        CHECK (account_type IN ('Bank','MobileWallet')),
    is_active BIT NOT NULL DEFAULT 1,
    created_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    updated_at DATETIME2(0),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id)
);
GO

-- 22. Payment: payment submitted by parent/student and reviewed by tutor.
CREATE TABLE Payment
(
    payment_id INT IDENTITY(1,1) PRIMARY KEY,
    fee_id INT,
    amount DECIMAL(10,2),
    payment_type VARCHAR(20),
    payment_date DATETIME DEFAULT GETDATE(),
    parent_status VARCHAR(20),
    tutor_status VARCHAR(20),
    remarks VARCHAR(200),
    submitted_by_user_id INT,
    transaction_reference VARCHAR(100),
    payment_proof_path VARCHAR(500),
    payment_status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (payment_status IN ('Pending','Accepted','Rejected')),
    rejection_reason NVARCHAR(500),
    reviewed_at DATETIME2(0),
    reviewed_by_tutor_id INT,
    account_id INT,
    paid_to_bank_name VARCHAR(100),
    paid_to_account_holder VARCHAR(150),
    paid_to_account_number VARCHAR(50),
    FOREIGN KEY (fee_id) REFERENCES Student_Course_Fee(fee_id),
    FOREIGN KEY (submitted_by_user_id) REFERENCES Users(user_id),
    FOREIGN KEY (reviewed_by_tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (account_id) REFERENCES Tutor_Payment_Account(account_id)
);
GO

/* ==========================================================
   STEP 7: REQUEST AND COURSE PLAN TABLES
   ========================================================== */

-- 23. Request_Group: groups all tutor requests for one student/course search.
CREATE TABLE Request_Group
(
    request_group_id INT IDENTITY(1,1) PRIMARY KEY,
    student_id INT NOT NULL,
    course_id INT NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(30) NOT NULL,
    current_request_id INT,
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
);
GO

-- 24. Study_Group: a group of students learning together.
CREATE TABLE Study_Group
(
    study_group_id INT IDENTITY(1,1) PRIMARY KEY,
    group_name VARCHAR(100) NOT NULL,
    created_by_student_id INT NOT NULL,
    course_id INT NOT NULL,
    tutor_id INT,
    max_students INT NOT NULL DEFAULT 10 CHECK (max_students <= 10),
    status VARCHAR(20) NOT NULL DEFAULT 'Open'
        CHECK (status IN ('Open','Full','Active','Completed','Cancelled')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (created_by_student_id) REFERENCES Student(student_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id)
);
GO

-- 25. Request: normal, reschedule and preschedule requests.
CREATE TABLE Request
(
    request_id INT IDENTITY(1,1) PRIMARY KEY,
    student_id INT,
    tutor_id INT,
    course_id INT,
    request_date DATETIME DEFAULT GETDATE(),
    Status VARCHAR(50),
    Time VARCHAR(100),
    class_date DATE,
    day VARCHAR(20),
    request_type VARCHAR(50),
    parent_request_id INT,
    learning_mode VARCHAR(20),
    learning_duration INT,
    learning_duration_unit VARCHAR(20),
    request_group_id INT,
    tutor_sequence INT,
    response_deadline DATETIME,
    study_group_id INT,
    original_class_date DATE,
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (request_group_id) REFERENCES Request_Group(request_group_id),
    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id)
);
GO

-- 26. Request_Slot: requested day/time slots.
CREATE TABLE Request_Slot
(
    request_slot_id INT IDENTITY(1,1) PRIMARY KEY,
    request_id INT NOT NULL,
    day VARCHAR(20) NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (request_id) REFERENCES Request(request_id),
    CHECK (start_time < end_time)
);
GO

-- 27. Request_Course_Plan: normal/accelerated course plan.
CREATE TABLE Request_Course_Plan
(
    plan_id INT IDENTITY(1,1) PRIMARY KEY,
    request_group_id INT NOT NULL UNIQUE,
    original_duration_weeks INT NOT NULL,
    original_classes_per_week INT NOT NULL,
    requested_duration_weeks INT NOT NULL,
    requested_classes_per_week INT NOT NULL,
    total_classes INT NOT NULL,
    plan_type VARCHAR(20) NOT NULL CHECK (plan_type IN ('Normal','Accelerated')),
    start_date DATE,
    target_end_date DATE,
    status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (status IN ('Pending','Approved','Rejected','Active','Completed','Left')),
    created_date DATETIME DEFAULT GETDATE(),
    tutor_remarks VARCHAR(500),
    approved_date DATETIME,
    approved_by_tutor_id INT,
    class_duration_minutes INT,
    FOREIGN KEY (request_group_id) REFERENCES Request_Group(request_group_id),
    FOREIGN KEY (approved_by_tutor_id) REFERENCES Tutor(tutor_id),
    CHECK (original_duration_weeks > 0),
    CHECK (original_classes_per_week > 0),
    CHECK (requested_duration_weeks > 0),
    CHECK (requested_classes_per_week > 0),
    CHECK (total_classes > 0)
);
GO

-- 28. Course_Plan_Session: individual classes inside a course plan.
CREATE TABLE Course_Plan_Session
(
    session_id INT IDENTITY(1,1) PRIMARY KEY,
    plan_id INT NOT NULL,
    class_number INT NOT NULL,
    week_number INT NOT NULL,
    class_date DATE NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Scheduled'
        CHECK (status IN ('Scheduled','Completed','Cancelled','Missed')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (plan_id) REFERENCES Request_Course_Plan(plan_id),
    CHECK (start_time < end_time),
    UNIQUE (plan_id, class_number)
);
GO

-- Request_Group.current_request_id points to Request, so add this relationship now.
ALTER TABLE Request_Group
ADD CONSTRAINT FK_RequestGroup_CurrentRequest
FOREIGN KEY (current_request_id) REFERENCES Request(request_id);
GO

/* ==========================================================
   STEP 8: STUDY GROUP, ROOM AND FRIEND TABLES
   ========================================================== */

-- 29. Student_Friend: student friendship requests.
CREATE TABLE Student_Friend
(
    friendship_id INT IDENTITY(1,1) PRIMARY KEY,
    student_id INT NOT NULL,
    friend_student_id INT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (status IN ('Pending','Accepted','Rejected','Blocked')),
    requested_date DATETIME DEFAULT GETDATE(),
    accepted_date DATETIME,
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (friend_student_id) REFERENCES Student(student_id),
    CHECK (student_id <> friend_student_id)
);
GO

-- 30. Study_Group_Member: students who joined a study group.
CREATE TABLE Study_Group_Member
(
    group_member_id INT IDENTITY(1,1) PRIMARY KEY,
    study_group_id INT NOT NULL,
    student_id INT NOT NULL,
    joined_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(20) NOT NULL DEFAULT 'Active'
        CHECK (status IN ('Active','Left','Removed')),
    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    UNIQUE (study_group_id, student_id)
);
GO

-- 31. Study_Group_Invitation: invitations to join study groups.
CREATE TABLE Study_Group_Invitation
(
    invitation_id INT IDENTITY(1,1) PRIMARY KEY,
    study_group_id INT NOT NULL,
    invited_student_id INT NOT NULL,
    invited_by_student_id INT NOT NULL,
    invitation_date DATETIME DEFAULT GETDATE(),
    status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (status IN ('Pending','Accepted','Rejected')),
    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id),
    FOREIGN KEY (invited_student_id) REFERENCES Student(student_id),
    FOREIGN KEY (invited_by_student_id) REFERENCES Student(student_id)
);
GO

-- 32. LT_Room_Schedule: available and unavailable room timings.
CREATE TABLE LT_Room_Schedule
(
    lt_schedule_id INT IDENTITY(1,1) PRIMARY KEY,
    lt_room_id INT NOT NULL,
    day VARCHAR(20) NOT NULL,
    time VARCHAR(100) NOT NULL,
    start_date DATE,
    end_date DATE,
    status VARCHAR(20) NOT NULL DEFAULT 'Available'
        CHECK (status IN ('Available','Unavailable')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (lt_room_id) REFERENCES LT_Room(lt_room_id)
);
GO

-- 33. LT_Room_Booking: room bookings for tutors and study groups.
CREATE TABLE LT_Room_Booking
(
    lt_booking_id INT IDENTITY(1,1) PRIMARY KEY,
    lt_room_id INT NOT NULL,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    study_group_id INT,
    day VARCHAR(20) NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    class_date DATE,
    status VARCHAR(20) NOT NULL DEFAULT 'Booked'
        CHECK (status IN ('Booked','Cancelled','Completed')),
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (lt_room_id) REFERENCES LT_Room(lt_room_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id),
    CHECK (start_time < end_time)
);
GO

/* ==========================================================
   STEP 9: COURSE LEAVE AND SETTLEMENT
   ========================================================== */

-- 34. Course_Leave_Settlement: records fee calculation when a course is left.
CREATE TABLE Course_Leave_Settlement
(
    settlement_id INT IDENTITY(1,1) PRIMARY KEY,
    request_group_id INT NOT NULL UNIQUE,
    fee_id INT NOT NULL,
    student_id INT NOT NULL,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    initiated_by_user_id INT NOT NULL,
    initiated_by_role VARCHAR(20) NOT NULL CHECK (initiated_by_role IN ('Student','Tutor')),
    completed_class_count INT NOT NULL,
    completed_hours DECIMAL(10,2) NOT NULL,
    hourly_rate DECIMAL(10,2) NOT NULL,
    payable_amount DECIMAL(10,2) NOT NULL,
    created_date DATETIME2(0) NOT NULL,
    FOREIGN KEY (request_group_id) REFERENCES Request_Group(request_group_id),
    FOREIGN KEY (fee_id) REFERENCES Student_Course_Fee(fee_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (initiated_by_user_id) REFERENCES Users(user_id),
    CHECK (completed_class_count >= 0),
    CHECK (completed_hours >= 0),
    CHECK (hourly_rate >= 0),
    CHECK (payable_amount >= 0)
);
GO

/* ==========================================================
   STEP 10: COMPLAINT TABLES
   ========================================================== */

-- 35. Complaint: complaints submitted by students or tutors.
CREATE TABLE Complaint
(
    complaint_id INT IDENTITY(1,1) PRIMARY KEY,
    complainant_user_id INT NOT NULL,
    accused_user_id INT NOT NULL,
    related_request_id INT,
    complaint_reason VARCHAR(80) NOT NULL,
    other_reason NVARCHAR(200),
    complaint_description NVARCHAR(4000) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Pending'
        CHECK (status IN ('Pending','UnderReview','Resolved','Rejected')),
    admin_response NVARCHAR(4000),
    reviewed_by_user_id INT,
    created_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    updated_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    resolved_at DATETIME2(0),
    FOREIGN KEY (complainant_user_id) REFERENCES Users(user_id),
    FOREIGN KEY (accused_user_id) REFERENCES Users(user_id),
    FOREIGN KEY (related_request_id) REFERENCES Request(request_id),
    FOREIGN KEY (reviewed_by_user_id) REFERENCES Users(user_id),
    CHECK (complainant_user_id <> accused_user_id),
    CHECK (complaint_reason IN
    ('Misbehavior / Misconduct','Unprofessional Behavior','Payment Issues',
     'Attendance Issues','Harassment / Inappropriate Behavior',
     'Violation of Terms and Conditions','Communication Issues','Other'))
);
GO

-- 36. Complaint_Status_History: keeps old and new complaint status.
CREATE TABLE Complaint_Status_History
(
    complaint_status_history_id INT IDENTITY(1,1) PRIMARY KEY,
    complaint_id INT NOT NULL,
    previous_status VARCHAR(20),
    new_status VARCHAR(20) NOT NULL,
    admin_response NVARCHAR(4000),
    changed_by_user_id INT NOT NULL,
    changed_by_role VARCHAR(20) NOT NULL
        CHECK (changed_by_role IN ('Student','Tutor','Admin')),
    created_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    FOREIGN KEY (complaint_id) REFERENCES Complaint(complaint_id),
    FOREIGN KEY (changed_by_user_id) REFERENCES Users(user_id)
);
GO

/* ==========================================================
   STEP 11: NOTIFICATION AND REMINDER TABLES
   ========================================================== */

-- 37. Notification: in-app notifications for users.
CREATE TABLE Notification
(
    notification_id BIGINT IDENTITY(1,1) PRIMARY KEY,
    user_id INT NOT NULL,
    notification_type VARCHAR(40) NOT NULL,
    title NVARCHAR(160) NOT NULL,
    message NVARCHAR(1000) NOT NULL,
    related_request_id INT,
    related_payment_id INT,
    related_class_id INT,
    is_read BIT NOT NULL DEFAULT 0,
    created_at DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
    read_at DATETIME2(0),
    dedupe_key VARCHAR(200) NOT NULL,
    action_route VARCHAR(80),
    action_id INT,
    FOREIGN KEY (user_id) REFERENCES Users(user_id),
    FOREIGN KEY (related_request_id) REFERENCES Request(request_id),
    FOREIGN KEY (related_payment_id) REFERENCES Payment(payment_id),
    FOREIGN KEY (related_class_id) REFERENCES Request(request_id),
    CHECK (notification_type IN
    ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder',
     'ClassRescheduled','PaymentRecorded','PaymentConfirmed')),
    CHECK ((is_read = 0 AND read_at IS NULL) OR (is_read = 1 AND read_at IS NOT NULL)),
    UNIQUE (user_id, dedupe_key)
);
GO

-- 38. Class_Reminder: reminder status for a confirmed class and its recipients.
CREATE TABLE Class_Reminder
(
    reminder_id INT IDENTITY(1,1) PRIMARY KEY,
    request_id INT NOT NULL,
    recipient_role VARCHAR(20) NOT NULL,
    tutor_id INT,
    student_id INT,
    sent_count INT NOT NULL DEFAULT 0,
    last_sent_at DATETIME,
    is_accepted BIT NOT NULL DEFAULT 0,
    accepted_at DATETIME,
    created_date DATETIME NOT NULL DEFAULT GETDATE(),
    FOREIGN KEY (request_id) REFERENCES Request(request_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    UNIQUE (request_id, recipient_role)
);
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

/* ==========================================================
   STEP 12: BASIC SAMPLE DATA
   These are only a few sample rows to demonstrate INSERT.
   Add the remaining real project data through your application.
   ========================================================== */

-- Add an admin user.
INSERT INTO Users (full_name, email, phone, cnic, password, role)
VALUES ('System Admin', 'admin@gmail.com', '03000000000',
        '0000000000000', 'Admin@123', 'Admin');
GO

-- Add programming languages.
INSERT INTO Programming_Language (language_name)
VALUES ('C'), ('C++'), ('Java'), ('Python'), ('C#'), ('JavaScript'),
       ('PHP'), ('Dart'), ('Kotlin'), ('Swift'), ('SQL');
GO
/* 1) Tutor - qualification, experience, location, coordinates,
      teaching mode and status (all existing columns). */
SELECT TOP (5)
    t.tutor_id,
    u.full_name           AS tutor_name,
    t.qualification,
    t.experience,
    t.location,
    t.Latitude,
    t.Longitude,
    t.radius,
    t.teaching_mode,
    t.status,
    u.account_status
FROM Tutor AS t
INNER JOIN Users AS u ON u.user_id = t.user_id;
GO

/* 2) Course + tutor hourly fee (used for the "Hourly Fee" row and the
      "Lowest fee" highlight). LEFT JOIN keeps tutors that have no rate row. */
SELECT TOP (10)
    tc.tutor_id,
    c.course_id,
    c.course_title,
    tc.institute,
    tc.grade,
    tc.lab_completed,
    tc.grade_verification_status,
    r.hourly_rate
FROM Tutor_Course AS tc
INNER JOIN Course AS c
    ON c.course_id = tc.course_id
LEFT JOIN Tutor_Course_Rate AS r
    ON r.tutor_id = tc.tutor_id
   AND r.course_id = tc.course_id
WHERE tc.grade_verification_status <> 'Rejected';
GO

/* 3) Ratings / total reviews per tutor for one course
      (same scope as the existing tutor search). */
SELECT
    f.tutor_id,
    COUNT(*)                        AS total_reviews,
    ROUND(AVG(CAST(f.rating AS FLOAT)), 1) AS average_rating
FROM Feedback AS f
WHERE f.feedback_by = 'Student'
  AND f.rating IS NOT NULL
  AND f.course_id = 1              -- << change to the course you test
GROUP BY f.tutor_id;
GO

/* 4) "View Profile" extra sections. */
SELECT TOP (5) * FROM Tutor_Previous_Teacher;
GO

SELECT TOP (5) * FROM Tutor_Course_Programming_Language;
GO

/* 5) Sanity check: the schema has NO profile picture column, which is why
      the app keeps drawing its initials avatar. */
SELECT
    TABLE_NAME,
    COLUMN_NAME
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME IN ('Users', 'Tutor')
  AND COLUMN_NAME LIKE '%picture%'
     OR COLUMN_NAME LIKE '%photo%'
     OR COLUMN_NAME LIKE '%image%';
GO


/* ==========================================================
   STEP 13: BASIC SQL COMMAND EXAMPLES
   Run these examples separately when you need them.
   Do not run UPDATE or DELETE examples without checking IDs.
   ========================================================== */

-- SELECT: display all records.
SELECT * FROM Users;
SELECT * FROM Student;
SELECT * FROM Tutor;
SELECT * FROM Course;

-- WHERE: display records that match a condition.
SELECT * FROM Users WHERE role = 'Student';
SELECT * FROM Course WHERE course_id = 1;

-- ORDER BY: show records in ascending or descending order.
SELECT * FROM Course ORDER BY course_title ASC;
SELECT * FROM Course ORDER BY course_id DESC;

-- INSERT: add one new record.
-- Example: create a student login account.
-- INSERT INTO Users (full_name, email, phone, role)
-- VALUES ('Ali Khan', 'ali@example.com', '03001234567', 'Student');

-- UPDATE: change an existing record.
-- Always use WHERE so that only the required row is changed.
-- UPDATE Course SET standard_duration_weeks = 12 WHERE course_id = 1;

-- DELETE: remove a record.
-- Always check related foreign keys before deleting.
-- DELETE FROM Course WHERE course_id = 3;

-- COUNT: count records.
SELECT COUNT(*) AS total_users FROM Users;
SELECT COUNT(*) AS total_courses FROM Course;

-- GROUP BY: count tutors according to teaching mode.
SELECT teaching_mode, COUNT(*) AS total_tutors
FROM Tutor
GROUP BY teaching_mode;

-- JOIN: show tutor name with tutor details.
SELECT Users.full_name, Tutor.qualification, Tutor.experience
FROM Users
INNER JOIN Tutor ON Users.user_id = Tutor.user_id;

-- JOIN: show student name and course title.
SELECT Users.full_name, Course.course_title
FROM Student
INNER JOIN Users ON Student.user_id = Users.user_id
INNER JOIN Student_Course ON Student.student_id = Student_Course.student_id
INNER JOIN Course ON Student_Course.course_id = Course.course_id;

-- Check the number of tables in this database.
SELECT name AS table_name
FROM sys.tables
ORDER BY name;
GO




--new 



/*
  House of Tutor - Class Cancellation Policy
  Reviewed against the repository's HouseOfTutor.sql schema.

  Apply manually to HouseofTutorDb only after checking the deployed schema and
  approving this migration. This script adds cancellation-request history and
  permits the four cancellation notification event types. It does not delete
  or rewrite existing rows.
*/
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

USE HouseofTutorDb;
GO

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




PRINT '--- Section 0: pre-flight diagnostics (read-only) ---';

SELECT c.name AS course_table_column,
       t.name AS type_name,
       c.max_length
FROM sys.columns c
JOIN sys.types  t ON t.user_type_id = c.user_type_id
WHERE c.object_id = OBJECT_ID('dbo.Course')
ORDER BY c.column_id;
GO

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

COMMIT TRANSACTION;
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


/* ============================================================================
   OPTIONAL — after Admin has fixed any rows reported above, validate the
   existing data against the new constraints (uncomment to run manually):
   ----------------------------------------------------------------------------
   ALTER TABLE dbo.Course                WITH CHECK CHECK CONSTRAINT CK_Course_VisitingFeeRange;
   ALTER TABLE dbo.Course                WITH CHECK CHECK CONSTRAINT CK_Course_NonVisitingFeeRange;
   ALTER TABLE dbo.Course                WITH CHECK CHECK CONSTRAINT CK_Course_VisitingGteNonVisiting;
   ALTER TABLE dbo.Tutor_Course_Rate     WITH CHECK CHECK CONSTRAINT CK_TutorCourseRate_VisitingFeeRange;
   ALTER TABLE dbo.Tutor_Course_Rate     WITH CHECK CHECK CONSTRAINT CK_TutorCourseRate_NonVisitingFeeRange;
   ALTER TABLE dbo.Tutor_Course_Rate     WITH CHECK CHECK CONSTRAINT CK_TutorCourseRate_VisitingGteNonVisiting;
   ============================================================================ */


/* ============================================================================
   ROLLBACK (manual, commented out — run ONLY on explicit approval;
   dropping columns loses any Visiting/Non-Visiting values set after go-live)
   ----------------------------------------------------------------------------
   ALTER TABLE dbo.Tutor_Course_Rate DROP CONSTRAINT CK_TutorCourseRate_VisitingFeeRange;
   ALTER TABLE dbo.Tutor_Course_Rate DROP CONSTRAINT CK_TutorCourseRate_NonVisitingFeeRange;
   ALTER TABLE dbo.Tutor_Course_Rate DROP CONSTRAINT CK_TutorCourseRate_VisitingGteNonVisiting;
   ALTER TABLE dbo.Course            DROP CONSTRAINT CK_Course_VisitingFeeRange;
   ALTER TABLE dbo.Course            DROP CONSTRAINT CK_Course_NonVisitingFeeRange;
   ALTER TABLE dbo.Course            DROP CONSTRAINT CK_Course_VisitingGteNonVisiting;

   ALTER TABLE dbo.Tutor_Course_Rate DROP COLUMN visiting_admin_set_min_hourly_rate;
   ALTER TABLE dbo.Tutor_Course_Rate DROP COLUMN visiting_admin_set_max_hourly_rate;
   ALTER TABLE dbo.Tutor_Course_Rate DROP COLUMN non_visiting_admin_set_min_hourly_rate;
   ALTER TABLE dbo.Tutor_Course_Rate DROP COLUMN non_visiting_admin_set_max_hourly_rate;
   ALTER TABLE dbo.Course            DROP COLUMN visiting_admin_set_min_hourly_rate;
   ALTER TABLE dbo.Course            DROP COLUMN visiting_admin_set_max_hourly_rate;
   ALTER TABLE dbo.Course            DROP COLUMN non_visiting_admin_set_min_hourly_rate;
   ALTER TABLE dbo.Course            DROP COLUMN non_visiting_admin_set_max_hourly_rate;
   ============================================================================ */
   /*
  Outside-Radius Teaching feature migration (SQL Server)
  Safe to re-run. Adds only opt-in preference + immutable request quote snapshot.
  Review and approve before running against any database. No records are deleted.
*/
IF COL_LENGTH('dbo.Tutor', 'accept_outside_radius') IS NULL
BEGIN
    ALTER TABLE dbo.Tutor
        ADD accept_outside_radius BIT NOT NULL
            CONSTRAINT DF_Tutor_accept_outside_radius DEFAULT (0) WITH VALUES;
END;
GO

IF COL_LENGTH('dbo.Request', 'is_outside_radius') IS NULL
BEGIN
    ALTER TABLE dbo.Request
        ADD is_outside_radius BIT NOT NULL
            CONSTRAINT DF_Request_is_outside_radius DEFAULT (0) WITH VALUES;
END;
GO

IF COL_LENGTH('dbo.Request', 'extra_travel_distance_km') IS NULL
BEGIN
    ALTER TABLE dbo.Request
        ADD extra_travel_distance_km DECIMAL(10,2) NULL;
END;
GO

IF COL_LENGTH('dbo.Request', 'extra_travel_time_minutes') IS NULL
BEGIN
    ALTER TABLE dbo.Request
        ADD extra_travel_time_minutes INT NULL;
END;
GO

IF COL_LENGTH('dbo.Request', 'additional_travel_fee') IS NULL
BEGIN
    ALTER TABLE dbo.Request
        ADD additional_travel_fee DECIMAL(10,2) NOT NULL
            CONSTRAINT DF_Request_additional_travel_fee DEFAULT (0) WITH VALUES;
END;
GO


SET XACT_ABORT ON;
BEGIN TRANSACTION;

IF COL_LENGTH(N'dbo.Course', N'visiting_admin_set_min_hourly_rate') IS NULL
    ALTER TABLE dbo.Course ADD visiting_admin_set_min_hourly_rate DECIMAL(10,2) NULL;
IF COL_LENGTH(N'dbo.Course', N'visiting_admin_set_max_hourly_rate') IS NULL
    ALTER TABLE dbo.Course ADD visiting_admin_set_max_hourly_rate DECIMAL(10,2) NULL;
IF COL_LENGTH(N'dbo.Course', N'non_visiting_admin_set_min_hourly_rate') IS NULL
    ALTER TABLE dbo.Course ADD non_visiting_admin_set_min_hourly_rate DECIMAL(10,2) NULL;
IF COL_LENGTH(N'dbo.Course', N'non_visiting_admin_set_max_hourly_rate') IS NULL
    ALTER TABLE dbo.Course ADD non_visiting_admin_set_max_hourly_rate DECIMAL(10,2) NULL;

IF COL_LENGTH(N'dbo.Tutor_Course_Rate', N'visiting_admin_set_min_hourly_rate') IS NULL
    ALTER TABLE dbo.Tutor_Course_Rate ADD visiting_admin_set_min_hourly_rate DECIMAL(10,2) NULL;
IF COL_LENGTH(N'dbo.Tutor_Course_Rate', N'visiting_admin_set_max_hourly_rate') IS NULL
    ALTER TABLE dbo.Tutor_Course_Rate ADD visiting_admin_set_max_hourly_rate DECIMAL(10,2) NULL;
IF COL_LENGTH(N'dbo.Tutor_Course_Rate', N'non_visiting_admin_set_min_hourly_rate') IS NULL
    ALTER TABLE dbo.Tutor_Course_Rate ADD non_visiting_admin_set_min_hourly_rate DECIMAL(10,2) NULL;
IF COL_LENGTH(N'dbo.Tutor_Course_Rate', N'non_visiting_admin_set_max_hourly_rate') IS NULL
    ALTER TABLE dbo.Tutor_Course_Rate ADD non_visiting_admin_set_max_hourly_rate DECIMAL(10,2) NULL;

COMMIT TRANSACTION;

-- Verify the additions. Each table should now show the four new columns.
SELECT TABLE_NAME, COLUMN_NAME, DATA_TYPE, NUMERIC_PRECISION, NUMERIC_SCALE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = N'dbo'
  AND TABLE_NAME IN (N'Course', N'Tutor_Course_Rate')
  AND COLUMN_NAME IN (
      N'visiting_admin_set_min_hourly_rate',
      N'visiting_admin_set_max_hourly_rate',
      N'non_visiting_admin_set_min_hourly_rate',
      N'non_visiting_admin_set_max_hourly_rate'
  )
ORDER BY TABLE_NAME, COLUMN_NAME;
GO


---attendance system
USE HouseofTutor;
GO

-- =============================================
-- 1. COURSE TOPICS
-- =============================================

CREATE TABLE Course_Topic
(
    topic_id INT IDENTITY(1,1) PRIMARY KEY,

    course_id INT NOT NULL,

    topic_name VARCHAR(200) NOT NULL,

    description VARCHAR(500) NULL,

    topic_order INT NULL,

    status VARCHAR(20) NOT NULL DEFAULT 'Active',

    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (course_id)
        REFERENCES Course(course_id),

    CONSTRAINT CK_CourseTopic_Status
        CHECK (status IN ('Active', 'Inactive')),

    CONSTRAINT UQ_Course_Topic
        UNIQUE (course_id, topic_name)
);
GO


-- =============================================
-- 2. GROUP CLASS
-- Stores every actual group class conducted
-- =============================================

CREATE TABLE Group_Class
(
    group_class_id INT IDENTITY(1,1) PRIMARY KEY,

    study_group_id INT NOT NULL,

    tutor_id INT NOT NULL,

    course_id INT NOT NULL,

    class_date DATE NOT NULL,

    start_time TIME NOT NULL,

    end_time TIME NOT NULL,

    status VARCHAR(20) NOT NULL DEFAULT 'Scheduled',

    remarks VARCHAR(500) NULL,

    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (study_group_id)
        REFERENCES Study_Group(study_group_id),

    FOREIGN KEY (tutor_id)
        REFERENCES Tutor(tutor_id),

    FOREIGN KEY (course_id)
        REFERENCES Course(course_id),

    CONSTRAINT CK_GroupClass_Status
        CHECK (status IN
        ('Scheduled', 'Completed', 'Cancelled')),

    CHECK (start_time < end_time)
);
GO


-- =============================================
-- 3. GROUP CLASS TOPICS
-- Multiple topics can be taught in one class
-- =============================================

CREATE TABLE Group_Class_Topic
(
    group_class_topic_id INT IDENTITY(1,1) PRIMARY KEY,

    group_class_id INT NOT NULL,

    topic_id INT NOT NULL,

    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (group_class_id)
        REFERENCES Group_Class(group_class_id),

    FOREIGN KEY (topic_id)
        REFERENCES Course_Topic(topic_id),

    CONSTRAINT UQ_GroupClass_Topic
        UNIQUE (group_class_id, topic_id)
);
GO


-- =============================================
-- 4. GROUP CLASS ATTENDANCE
-- One attendance record per student per class
-- =============================================

CREATE TABLE Group_Class_Attendance
(
    attendance_id INT IDENTITY(1,1) PRIMARY KEY,

    group_class_id INT NOT NULL,

    student_id INT NOT NULL,

    attendance_status VARCHAR(20) NOT NULL,

    marked_by_tutor_id INT NOT NULL,

    marked_date DATETIME DEFAULT GETDATE(),

    remarks VARCHAR(300) NULL,

    FOREIGN KEY (group_class_id)
        REFERENCES Group_Class(group_class_id),

    FOREIGN KEY (student_id)
        REFERENCES Student(student_id),

    FOREIGN KEY (marked_by_tutor_id)
        REFERENCES Tutor(tutor_id),

    CONSTRAINT CK_Attendance_Status
        CHECK (attendance_status IN
        ('Present', 'Absent', 'Late', 'Excused')),

    CONSTRAINT UQ_Class_Student_Attendance
        UNIQUE (group_class_id, student_id)
);
GO


-- =============================================
-- 5. MAKEUP CLASS
-- Tutor creates make-up classes for missed topics
-- =============================================

CREATE TABLE Makeup_Class
(
    makeup_class_id INT IDENTITY(1,1) PRIMARY KEY,

    tutor_id INT NOT NULL,

    course_id INT NOT NULL,

    study_group_id INT NOT NULL,

    class_date DATE NOT NULL,

    start_time TIME NOT NULL,

    end_time TIME NOT NULL,

    status VARCHAR(20) NOT NULL DEFAULT 'Scheduled',

    remarks VARCHAR(500) NULL,

    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (tutor_id)
        REFERENCES Tutor(tutor_id),

    FOREIGN KEY (course_id)
        REFERENCES Course(course_id),

    FOREIGN KEY (study_group_id)
        REFERENCES Study_Group(study_group_id),

    CONSTRAINT CK_MakeupClass_Status
        CHECK (status IN
        ('Scheduled', 'Completed', 'Cancelled')),

    CHECK (start_time < end_time)
);
GO


-- =============================================
-- 6. MAKEUP CLASS TOPICS
-- One make-up class can cover multiple topics
-- =============================================

CREATE TABLE Makeup_Class_Topic
(
    makeup_topic_id INT IDENTITY(1,1) PRIMARY KEY,

    makeup_class_id INT NOT NULL,

    topic_id INT NOT NULL,

    FOREIGN KEY (makeup_class_id)
        REFERENCES Makeup_Class(makeup_class_id),

    FOREIGN KEY (topic_id)
        REFERENCES Course_Topic(topic_id),

    CONSTRAINT UQ_Makeup_Topic
        UNIQUE (makeup_class_id, topic_id)
);
GO


-- =============================================
-- 7. MAKEUP CLASS STUDENTS
-- Multiple students can join one make-up class
-- =============================================

CREATE TABLE Makeup_Class_Student
(
    makeup_student_id INT IDENTITY(1,1) PRIMARY KEY,

    makeup_class_id INT NOT NULL,

    student_id INT NOT NULL,

    invitation_status VARCHAR(20) NOT NULL DEFAULT 'Invited',

    attendance_status VARCHAR(20) NULL,

    selected_date DATETIME DEFAULT GETDATE(),

    remarks VARCHAR(300) NULL,

    FOREIGN KEY (makeup_class_id)
        REFERENCES Makeup_Class(makeup_class_id),

    FOREIGN KEY (student_id)
        REFERENCES Student(student_id),

    CONSTRAINT CK_Makeup_Invitation_Status
        CHECK (invitation_status IN
        ('Invited', 'Accepted', 'Rejected')),

    CONSTRAINT CK_Makeup_Attendance_Status
        CHECK (attendance_status IS NULL OR
        attendance_status IN
        ('Present', 'Absent', 'Late', 'Excused')),

    CONSTRAINT UQ_Makeup_Student
        UNIQUE (makeup_class_id, student_id)
);
GO


-- =============================================
-- 8. IN-APP NOTIFICATIONS
-- Only in-app notifications, no push service
-- =============================================

CREATE TABLE InApp_Notification
(
    notification_id INT IDENTITY(1,1) PRIMARY KEY,

    user_id INT NOT NULL,

    title VARCHAR(150) NOT NULL,

    message VARCHAR(500) NOT NULL,

    notification_type VARCHAR(50) NOT NULL,

    reference_id INT NULL,

    is_read BIT NOT NULL DEFAULT 0,

    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (user_id)
        REFERENCES Users(user_id)
);
GO


-- =============================================
-- 9. PARENT-STUDENT RELATIONSHIP
-- Required to securely show children's attendance
-- =============================================

CREATE TABLE Parent_Student
(
    parent_student_id INT IDENTITY(1,1) PRIMARY KEY,

    parent_user_id INT NOT NULL,

    student_id INT NOT NULL,

    relationship VARCHAR(30) NULL,

    created_date DATETIME DEFAULT GETDATE(),

    FOREIGN KEY (parent_user_id)
        REFERENCES Users(user_id),

    FOREIGN KEY (student_id)
        REFERENCES Student(student_id),

    CONSTRAINT UQ_Parent_Student
        UNIQUE (parent_user_id, student_id)
);
GO


-- =============================================
-- 10. PERFORMANCE INDEXES
-- =============================================

CREATE INDEX IX_GroupClass_StudyGroup
ON Group_Class(study_group_id, class_date);

CREATE INDEX IX_GroupClassAttendance_Student
ON Group_Class_Attendance(student_id, group_class_id);

CREATE INDEX IX_GroupClassTopic_Class
ON Group_Class_Topic(group_class_id);

CREATE INDEX IX_CourseTopic_Course
ON Course_Topic(course_id, status);

CREATE INDEX IX_MakeupClass_Tutor
ON Makeup_Class(tutor_id, class_date);

CREATE INDEX IX_MakeupStudent_Student
ON Makeup_Class_Student(student_id);

CREATE INDEX IX_Notification_User
ON InApp_Notification(user_id, is_read, created_date);
GO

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






-- Topic-based attendance and make-up classes.
-- Same table definitions as the House of Tutor database script. Safe to run more than
-- once: it only creates what is missing, and changes no existing table or data.

IF OBJECT_ID('dbo.Course_Topic', 'U') IS NULL
CREATE TABLE dbo.Course_Topic
(
    topic_id INT IDENTITY(1,1) PRIMARY KEY,
    course_id INT NOT NULL,
    topic_name VARCHAR(200) NOT NULL,
    description VARCHAR(500) NULL,
    topic_order INT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Active',
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    CONSTRAINT CK_CourseTopic_Status CHECK (status IN ('Active', 'Inactive')),
    CONSTRAINT UQ_Course_Topic UNIQUE (course_id, topic_name)
);
GO

IF OBJECT_ID('dbo.Group_Class', 'U') IS NULL
CREATE TABLE dbo.Group_Class
(
    group_class_id INT IDENTITY(1,1) PRIMARY KEY,
    study_group_id INT NOT NULL,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    class_date DATE NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Scheduled',
    remarks VARCHAR(500) NULL,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    CONSTRAINT CK_GroupClass_Status CHECK (status IN ('Scheduled', 'Completed', 'Cancelled')),
    CHECK (start_time < end_time)
);
GO

IF OBJECT_ID('dbo.Group_Class_Topic', 'U') IS NULL
CREATE TABLE dbo.Group_Class_Topic
(
    group_class_topic_id INT IDENTITY(1,1) PRIMARY KEY,
    group_class_id INT NOT NULL,
    topic_id INT NOT NULL,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (group_class_id) REFERENCES Group_Class(group_class_id),
    FOREIGN KEY (topic_id) REFERENCES Course_Topic(topic_id),
    CONSTRAINT UQ_GroupClass_Topic UNIQUE (group_class_id, topic_id)
);
GO

IF OBJECT_ID('dbo.Group_Class_Attendance', 'U') IS NULL
CREATE TABLE dbo.Group_Class_Attendance
(
    attendance_id INT IDENTITY(1,1) PRIMARY KEY,
    group_class_id INT NOT NULL,
    student_id INT NOT NULL,
    attendance_status VARCHAR(20) NOT NULL,
    marked_by_tutor_id INT NOT NULL,
    marked_date DATETIME DEFAULT GETDATE(),
    remarks VARCHAR(300) NULL,
    FOREIGN KEY (group_class_id) REFERENCES Group_Class(group_class_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    FOREIGN KEY (marked_by_tutor_id) REFERENCES Tutor(tutor_id),
    CONSTRAINT CK_Attendance_Status CHECK (attendance_status IN ('Present', 'Absent', 'Late', 'Excused')),
    CONSTRAINT UQ_Class_Student_Attendance UNIQUE (group_class_id, student_id)
);
GO

IF OBJECT_ID('dbo.Makeup_Class', 'U') IS NULL
CREATE TABLE dbo.Makeup_Class
(
    makeup_class_id INT IDENTITY(1,1) PRIMARY KEY,
    tutor_id INT NOT NULL,
    course_id INT NOT NULL,
    study_group_id INT NOT NULL,
    class_date DATE NOT NULL,
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'Scheduled',
    remarks VARCHAR(500) NULL,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (tutor_id) REFERENCES Tutor(tutor_id),
    FOREIGN KEY (course_id) REFERENCES Course(course_id),
    FOREIGN KEY (study_group_id) REFERENCES Study_Group(study_group_id),
    CONSTRAINT CK_MakeupClass_Status CHECK (status IN ('Scheduled', 'Completed', 'Cancelled')),
    CHECK (start_time < end_time)
);
GO

IF OBJECT_ID('dbo.Makeup_Class_Topic', 'U') IS NULL
CREATE TABLE dbo.Makeup_Class_Topic
(
    makeup_topic_id INT IDENTITY(1,1) PRIMARY KEY,
    makeup_class_id INT NOT NULL,
    topic_id INT NOT NULL,
    FOREIGN KEY (makeup_class_id) REFERENCES Makeup_Class(makeup_class_id),
    FOREIGN KEY (topic_id) REFERENCES Course_Topic(topic_id),
    CONSTRAINT UQ_Makeup_Topic UNIQUE (makeup_class_id, topic_id)
);
GO

IF OBJECT_ID('dbo.Makeup_Class_Student', 'U') IS NULL
CREATE TABLE dbo.Makeup_Class_Student
(
    makeup_student_id INT IDENTITY(1,1) PRIMARY KEY,
    makeup_class_id INT NOT NULL,
    student_id INT NOT NULL,
    invitation_status VARCHAR(20) NOT NULL DEFAULT 'Invited',
    attendance_status VARCHAR(20) NULL,
    selected_date DATETIME DEFAULT GETDATE(),
    remarks VARCHAR(300) NULL,
    FOREIGN KEY (makeup_class_id) REFERENCES Makeup_Class(makeup_class_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    CONSTRAINT CK_Makeup_Invitation_Status CHECK (invitation_status IN ('Invited', 'Accepted', 'Rejected')),
    CONSTRAINT CK_Makeup_Attendance_Status CHECK (attendance_status IS NULL OR
        attendance_status IN ('Present', 'Absent', 'Late', 'Excused')),
    CONSTRAINT UQ_Makeup_Student UNIQUE (makeup_class_id, student_id)
);
GO

IF OBJECT_ID('dbo.InApp_Notification', 'U') IS NULL
CREATE TABLE dbo.InApp_Notification
(
    notification_id INT IDENTITY(1,1) PRIMARY KEY,
    user_id INT NOT NULL,
    title VARCHAR(150) NOT NULL,
    message VARCHAR(500) NOT NULL,
    notification_type VARCHAR(50) NOT NULL,
    reference_id INT NULL,
    is_read BIT NOT NULL DEFAULT 0,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (user_id) REFERENCES Users(user_id)
);
GO

IF OBJECT_ID('dbo.Parent_Student', 'U') IS NULL
CREATE TABLE dbo.Parent_Student
(
    parent_student_id INT IDENTITY(1,1) PRIMARY KEY,
    parent_user_id INT NOT NULL,
    student_id INT NOT NULL,
    relationship VARCHAR(30) NULL,
    created_date DATETIME DEFAULT GETDATE(),
    FOREIGN KEY (parent_user_id) REFERENCES Users(user_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id),
    CONSTRAINT UQ_Parent_Student UNIQUE (parent_user_id, student_id)
);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_GroupClass_StudyGroup' AND object_id = OBJECT_ID('dbo.Group_Class'))
    CREATE INDEX IX_GroupClass_StudyGroup ON dbo.Group_Class(study_group_id, class_date);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_GroupClassAttendance_Student' AND object_id = OBJECT_ID('dbo.Group_Class_Attendance'))
    CREATE INDEX IX_GroupClassAttendance_Student ON dbo.Group_Class_Attendance(student_id, group_class_id);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_GroupClassTopic_Class' AND object_id = OBJECT_ID('dbo.Group_Class_Topic'))
    CREATE INDEX IX_GroupClassTopic_Class ON dbo.Group_Class_Topic(group_class_id);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_CourseTopic_Course' AND object_id = OBJECT_ID('dbo.Course_Topic'))
    CREATE INDEX IX_CourseTopic_Course ON dbo.Course_Topic(course_id, status);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_MakeupClass_Tutor' AND object_id = OBJECT_ID('dbo.Makeup_Class'))
    CREATE INDEX IX_MakeupClass_Tutor ON dbo.Makeup_Class(tutor_id, class_date);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_MakeupStudent_Student' AND object_id = OBJECT_ID('dbo.Makeup_Class_Student'))
    CREATE INDEX IX_MakeupStudent_Student ON dbo.Makeup_Class_Student(student_id);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'IX_Notification_User' AND object_id = OBJECT_ID('dbo.InApp_Notification'))
    CREATE INDEX IX_Notification_User ON dbo.InApp_Notification(user_id, is_read, created_date);
GO


   select * from Users
