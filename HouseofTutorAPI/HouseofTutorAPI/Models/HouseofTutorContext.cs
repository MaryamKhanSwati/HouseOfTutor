using System;
using System.Collections.Generic;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Models;

public partial class HouseofTutorContext : DbContext
{
    public HouseofTutorContext()
    {
    }

    public HouseofTutorContext(DbContextOptions<HouseofTutorContext> options)
        : base(options)
    {
    }

    public virtual DbSet<Course> Courses { get; set; }

    public virtual DbSet<CourseCode> CourseCodes { get; set; }

    public virtual DbSet<CoursePlanSession> CoursePlanSessions { get; set; }

    public virtual DbSet<CourseLeaveSettlement> CourseLeaveSettlements { get; set; }

    public virtual DbSet<Complaint> Complaints { get; set; }

    public virtual DbSet<ComplaintStatusHistory> ComplaintStatusHistories { get; set; }

    public virtual DbSet<Feedback> Feedbacks { get; set; }

    public virtual DbSet<LtRoom> LtRooms { get; set; }

    public virtual DbSet<LtRoomBooking> LtRoomBookings { get; set; }

    public virtual DbSet<LtRoomSchedule> LtRoomSchedules { get; set; }

    public virtual DbSet<Payment> Payments { get; set; }

    public virtual DbSet<ProgrammingLanguage> ProgrammingLanguages { get; set; }

    public virtual DbSet<Request> Requests { get; set; }

    public virtual DbSet<ClassCancellationRequest> ClassCancellationRequests { get; set; }

    public virtual DbSet<RequestCoursePlan> RequestCoursePlans { get; set; }

    public virtual DbSet<RequestGroup> RequestGroups { get; set; }

    public virtual DbSet<Schedule> Schedules { get; set; }

    public virtual DbSet<Student> Students { get; set; }

    public virtual DbSet<StudentCourse> StudentCourses { get; set; }

    public virtual DbSet<StudentCourseContent> StudentCourseContents { get; set; }

    public virtual DbSet<StudentCourseFee> StudentCourseFees { get; set; }

    public virtual DbSet<StudentFriend> StudentFriends { get; set; }

    public virtual DbSet<StudentFavouriteTutor> StudentFavouriteTutors { get; set; }

    public virtual DbSet<StudentSchedule> StudentSchedules { get; set; }

    public virtual DbSet<StudyGroup> StudyGroups { get; set; }

    public virtual DbSet<StudyGroupInvitation> StudyGroupInvitations { get; set; }

    public virtual DbSet<StudyGroupMember> StudyGroupMembers { get; set; }

    public virtual DbSet<Tutor> Tutors { get; set; }

    public virtual DbSet<TutorCourse> TutorCourses { get; set; }

    public virtual DbSet<TutorCourseEvidence> TutorCourseEvidences { get; set; }

    public virtual DbSet<TutorCourseRate> TutorCourseRates { get; set; }

    public virtual DbSet<TutorPreviousTeacher> TutorPreviousTeachers { get; set; }

    public virtual DbSet<TutorCourseProgrammingLanguage> TutorCourseProgrammingLanguages { get; set; }

    public virtual DbSet<AccountRestoreRequest> AccountRestoreRequests { get; set; } = null!;
    public DbSet<RequestSlot> RequestSlots { get; set; }

    public virtual DbSet<ClassReminder> ClassReminders { get; set; } = null!;

    public virtual DbSet<Notification> Notifications { get; set; }

    public virtual DbSet<ChatMessage> ChatMessages { get; set; }

    public virtual DbSet<ParentStudent> ParentStudents { get; set; }

    public virtual DbSet<TutorPaymentAccount> TutorPaymentAccounts { get; set; }

    public virtual DbSet<User> Users { get; set; }

    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder) { }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        //modelBuilder.Entity<Course>(entity =>
        //{
        //    entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AEB9F1622F");

        //    entity.ToTable("Course");

        //    entity.Property(e => e.CourseId).HasColumnName("course_id");
        //    entity.Property(e => e.AdminSetMaxHourlyRate)
        //        .HasColumnType("decimal(10, 2)")
        //        .HasColumnName("admin_set_max_hourly_rate");
        //    entity.Property(e => e.AdminSetMinHourlyRate)
        //        .HasColumnType("decimal(10, 2)")
        //        .HasColumnName("admin_set_min_hourly_rate");
        //    entity.Property(e => e.CourseTitle)
        //        .HasMaxLength(100)
        //        .IsUnicode(false)
        //        .HasColumnName("course_title");
        //    entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
        //    entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
        //    entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
        //    entity.Property(e => e.TotalStandardClasses)
        //        .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
        //        .HasColumnName("total_standard_classes");
        //});


        modelBuilder.Entity<Course>(entity =>
        {
            entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AE155F5DF4");

            entity.ToTable("Course");

            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.AdminSetMaxHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("admin_set_max_hourly_rate");
            entity.Property(e => e.AdminSetMinHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("admin_set_min_hourly_rate");
            entity.Property(e => e.VisitingAdminSetMinHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("visiting_admin_set_min_hourly_rate");
            entity.Property(e => e.VisitingAdminSetMaxHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("visiting_admin_set_max_hourly_rate");
            entity.Property(e => e.NonVisitingAdminSetMinHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("non_visiting_admin_set_min_hourly_rate");
            entity.Property(e => e.NonVisitingAdminSetMaxHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("non_visiting_admin_set_max_hourly_rate");
            entity.Property(e => e.CourseTitle)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("course_title");
            entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
            entity.Property(e => e.IsProgramming).HasColumnName("is_programming");
            entity.Property(e => e.ProgrammingLanguage)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("programming_language");
            entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
            entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
            entity.Property(e => e.TotalStandardClasses)
                .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
                .HasColumnName("total_standard_classes");
        });

        modelBuilder.Entity<CourseCode>(entity =>
        {
            entity.HasKey(e => e.CourseCodeId).HasName("PK__Course_C__ED853DAC522565D9");

            entity.ToTable("Course_Code");

            entity.HasIndex(e => e.CourseCode1, "IX_CourseCode_Code");

            entity.HasIndex(e => new { e.Institute, e.CourseCode1, e.Program }, "UQ_Course_Code").IsUnique();

            entity.Property(e => e.CourseCodeId).HasColumnName("course_code_id");
            entity.Property(e => e.CourseCode1)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("course_code");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.Description)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("description");
            entity.Property(e => e.Institute)
                .HasMaxLength(150)
                .IsUnicode(false)
                .HasColumnName("institute");
            entity.Property(e => e.Program)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("program");

            entity.HasOne(d => d.Course).WithMany(p => p.CourseCodes)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Course_Co__cours__3DE82FB7");
        });

        modelBuilder.Entity<CoursePlanSession>(entity =>
        {
            entity.HasKey(e => e.SessionId).HasName("PK__Course_P__69B13FDCE707B46D");

            entity.ToTable("Course_Plan_Session");

            entity.HasIndex(e => new { e.PlanId, e.ClassNumber }, "UQ__Course_P__35AC26BE9344BB0B").IsUnique();

            entity.Property(e => e.SessionId).HasColumnName("session_id");
            entity.Property(e => e.ClassDate).HasColumnName("class_date");
            entity.Property(e => e.ClassNumber).HasColumnName("class_number");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.EndTime).HasColumnName("end_time");
            entity.Property(e => e.PlanId).HasColumnName("plan_id");
            entity.Property(e => e.StartTime).HasColumnName("start_time");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Scheduled")
                .HasColumnName("status");
            entity.Property(e => e.WeekNumber).HasColumnName("week_number");

            entity.HasOne(d => d.Plan).WithMany(p => p.CoursePlanSessions)
                .HasForeignKey(d => d.PlanId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Course_Pl__plan___51EF2864");
        });

        modelBuilder.Entity<Feedback>(entity =>
        {
            entity.HasKey(e => e.FeedbackId).HasName("PK__Feedback__7A6B2B8C35A2CDED");

            entity.ToTable("Feedback");

            entity.Property(e => e.FeedbackId).HasColumnName("feedback_id");
            entity.Property(e => e.Comment)
                .HasMaxLength(255)
                .IsUnicode(false)
                .HasColumnName("comment");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.FeedbackBy)
                .HasMaxLength(20)
                .HasColumnName("feedback_by");
            entity.Property(e => e.FeedbackDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("feedback_date");
            entity.Property(e => e.Rating).HasColumnName("rating");
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

            entity.HasOne(d => d.Course).WithMany(p => p.Feedbacks)
                .HasForeignKey(d => d.CourseId)
                .HasConstraintName("FK__Feedback__course__66603565");

            entity.HasOne(d => d.Student).WithMany(p => p.Feedbacks)
                .HasForeignKey(d => d.StudentId)
                .HasConstraintName("FK__Feedback__studen__6477ECF3");

            entity.HasOne(d => d.Tutor).WithMany(p => p.Feedbacks)
                .HasForeignKey(d => d.TutorId)
                .HasConstraintName("FK__Feedback__tutor___656C112C");
        });

        modelBuilder.Entity<LtRoom>(entity =>
        {
            entity.HasKey(e => e.LtRoomId).HasName("PK__LT_Room__C7493DA17983D96F");

            entity.ToTable("LT_Room");

            entity.HasIndex(e => e.RoomName, "UQ__LT_Room__1B7D99CD7085811F").IsUnique();

            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
            entity.Property(e => e.Capacity)
                .HasDefaultValue(3)
                .HasColumnName("capacity");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.RoomName)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("room_name");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Active")
                .HasColumnName("status");
        });

        modelBuilder.Entity<LtRoomBooking>(entity =>
        {
            entity.HasKey(e => e.LtBookingId).HasName("PK__LT_Room___4ECCAA7FB90BA073");

            entity.ToTable("LT_Room_Booking");

            entity.Property(e => e.LtBookingId).HasColumnName("lt_booking_id");
            entity.Property(e => e.ClassDate).HasColumnName("class_date");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.Day)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("day");
            entity.Property(e => e.EndTime).HasColumnName("end_time");
            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
            entity.Property(e => e.StartTime).HasColumnName("start_time");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Booked")
                .HasColumnName("status");
            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

            entity.HasOne(d => d.Course).WithMany(p => p.LtRoomBookings)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__LT_Room_B__cours__0C50D423");

            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomBookings)
                .HasForeignKey(d => d.LtRoomId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__LT_Room_B__lt_ro__0A688BB1");

            entity.HasOne(d => d.StudyGroup).WithMany(p => p.LtRoomBookings)
                .HasForeignKey(d => d.StudyGroupId)
                .HasConstraintName("FK__LT_Room_B__study__0D44F85C");

            entity.HasOne(d => d.Tutor).WithMany(p => p.LtRoomBookings)
                .HasForeignKey(d => d.TutorId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__LT_Room_B__tutor__0B5CAFEA");
        });

        modelBuilder.Entity<LtRoomSchedule>(entity =>
        {
            entity.HasKey(e => e.LtScheduleId).HasName("PK__LT_Room___6866EEFA2BF64480");

            entity.ToTable("LT_Room_Schedule");

            entity.Property(e => e.LtScheduleId).HasColumnName("lt_schedule_id");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.Day)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("day");
            entity.Property(e => e.EndDate).HasColumnName("end_date");
            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
            entity.Property(e => e.StartDate).HasColumnName("start_date");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Available")
                .HasColumnName("status");
            entity.Property(e => e.Time)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("time");

            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomSchedules)
                .HasForeignKey(d => d.LtRoomId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__LT_Room_S__lt_ro__6BE40491");
        });

        //modelBuilder.Entity<Payment>(entity =>
        //{
        //    entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

        //    entity.ToTable("Payment");

        //    entity.Property(e => e.PaymentId).HasColumnName("payment_id");
        //    entity.Property(e => e.Amount)
        //        .HasColumnType("decimal(10, 2)")
        //        .HasColumnName("amount");
        //    entity.Property(e => e.FeeId).HasColumnName("fee_id");
        //    entity.Property(e => e.ParentStatus)
        //        .HasMaxLength(20)
        //        .IsUnicode(false)
        //        .HasColumnName("parent_status");
        //    entity.Property(e => e.PaymentDate)
        //        .HasDefaultValueSql("(getdate())")
        //        .HasColumnType("datetime")
        //        .HasColumnName("payment_date");
        //    entity.Property(e => e.PaymentType)
        //        .HasMaxLength(20)
        //        .IsUnicode(false)
        //        .HasColumnName("payment_type");
        //    entity.Property(e => e.Remarks)
        //        .HasMaxLength(200)
        //        .IsUnicode(false)
        //        .HasColumnName("remarks");
        //    entity.Property(e => e.TutorStatus)
        //        .HasMaxLength(20)
        //        .IsUnicode(false)
        //        .HasColumnName("tutor_status");

        //    entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
        //        .HasForeignKey(d => d.FeeId)
        //        .HasConstraintName("FK__Payment__fee_id__2645B050");
        //});
        modelBuilder.Entity<TutorPaymentAccount>(entity =>
        {
            entity.ToTable("Tutor_Payment_Account");

            entity.HasKey(e => e.AccountId);

            entity.Property(e => e.AccountId).HasColumnName("account_id");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

            entity.Property(e => e.BankName)
                .HasMaxLength(100).IsUnicode(false)
                .HasColumnName("bank_name");

            entity.Property(e => e.AccountHolderName)
                .HasMaxLength(150).IsUnicode(false)
                .HasColumnName("account_holder_name");

            entity.Property(e => e.AccountNumber)
                .HasMaxLength(50).IsUnicode(false)
                .HasColumnName("account_number");

            entity.Property(e => e.AccountType)
                .HasMaxLength(20).IsUnicode(false)
                .HasColumnName("account_type");

            entity.Property(e => e.IsActive).HasColumnName("is_active");
            entity.Property(e => e.CreatedAt).HasColumnName("created_at");
            entity.Property(e => e.UpdatedAt).HasColumnName("updated_at");

            entity.HasOne(e => e.Tutor)
                .WithMany()
                .HasForeignKey(e => e.TutorId)
                .OnDelete(DeleteBehavior.Restrict);
        });

        modelBuilder.Entity<ParentStudent>(entity =>
        {
            entity.ToTable("Parent_Student");

            entity.HasKey(e => e.ParentStudentId);

            entity.Property(e => e.ParentStudentId)
                .HasColumnName("parent_student_id");

            entity.Property(e => e.ParentUserId)
                .HasColumnName("parent_user_id");

            entity.Property(e => e.StudentId)
                .HasColumnName("student_id");

            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("status");

            entity.Property(e => e.CreatedAt)
                .HasColumnName("created_at");

            entity.HasIndex(e => new { e.ParentUserId, e.StudentId })
                .IsUnique();
        });

        modelBuilder.Entity<Payment>(entity =>
        {
            entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

            entity.ToTable("Payment");

            entity.Property(e => e.PaymentId).HasColumnName("payment_id");
            entity.Property(e => e.Amount)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("amount");
            entity.Property(e => e.FeeId).HasColumnName("fee_id");
            entity.Property(e => e.ParentStatus)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("parent_status");
            entity.Property(e => e.PaymentDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("payment_date");
            entity.Property(e => e.PaymentType)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("payment_type");
            entity.Property(e => e.Remarks)
                .HasMaxLength(200)
                .IsUnicode(false)
                .HasColumnName("remarks");
            entity.Property(e => e.TutorStatus)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("tutor_status");

            entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
                .HasForeignKey(d => d.FeeId)
                .HasConstraintName("FK__Payment__fee_id__2645B050");
            entity.Property(e => e.SubmittedByUserId)
        .HasColumnName("submitted_by_user_id");

            entity.Property(e => e.TransactionReference)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("transaction_reference");

            entity.Property(e => e.PaymentProofPath)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("payment_proof_path");

            entity.Property(e => e.PaymentStatus)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("payment_status")
                .HasDefaultValue("Pending");

            entity.Property(e => e.RejectionReason)
                .HasMaxLength(500)
                .HasColumnName("rejection_reason");

            entity.Property(e => e.ReviewedAt)
                .HasColumnName("reviewed_at")
                .HasColumnType("datetime2(0)");

            entity.Property(e => e.ReviewedByTutorId)
                .HasColumnName("reviewed_by_tutor_id");

            entity.Property(e => e.AccountId)
                .HasColumnName("account_id");

            entity.Property(e => e.PaidToBankName)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("paid_to_bank_name");

            entity.Property(e => e.PaidToAccountHolder)
                .HasMaxLength(150)
                .IsUnicode(false)
                .HasColumnName("paid_to_account_holder");

            entity.Property(e => e.PaidToAccountNumber)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("paid_to_account_number");

            entity.HasOne<TutorPaymentAccount>()
                .WithMany()
                .HasForeignKey(e => e.AccountId)
                .OnDelete(DeleteBehavior.Restrict);

            entity.HasOne<User>()
                .WithMany()
                .HasForeignKey(e => e.SubmittedByUserId)
                .OnDelete(DeleteBehavior.Restrict);

            entity.HasOne<Tutor>()
                .WithMany()
                .HasForeignKey(e => e.ReviewedByTutorId)
                .OnDelete(DeleteBehavior.Restrict);

        });

        modelBuilder.Entity<ProgrammingLanguage>(entity =>
        {
            entity.HasKey(e => e.LanguageId).HasName("PK__Programm__804CF6B324CAF069");

            entity.ToTable("Programming_Language");

            entity.HasIndex(e => e.LanguageName, "UQ__Programm__9CE823832DBD0393").IsUnique();

            entity.Property(e => e.LanguageId).HasColumnName("language_id");
            entity.Property(e => e.LanguageName)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("language_name");
            entity.Property(e => e.Status)
                .HasDefaultValue(true)
                .HasColumnName("status");
        });

        modelBuilder.Entity<Request>(entity =>
        {
            entity.HasKey(e => e.RequestId).HasName("PK__Request__18D3B90F519F4A7A");

            entity.ToTable("Request");

            entity.Property(e => e.RequestId).HasColumnName("request_id");
            entity.Property(e => e.ClassDate).HasColumnName("class_date");
            entity.Property(e => e.OriginalClassDate).HasColumnName("original_class_date");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.Day)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("day");
            entity.Property(e => e.LearningDuration).HasColumnName("learning_duration");
            entity.Property(e => e.LearningDurationUnit)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("learning_duration_unit");
            entity.Property(e => e.LearningMode)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("learning_mode");
            entity.Property(e => e.ParentRequestId).HasColumnName("parent_request_id");
            entity.Property(e => e.RequestDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("request_date");
            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
            entity.Property(e => e.RequestType)
                .HasMaxLength(50)
                .IsUnicode(false)
                .HasColumnName("request_type");
            entity.Property(e => e.ResponseDeadline)
                .HasColumnType("datetime")
                .HasColumnName("response_deadline");
            entity.Property(e => e.Status)
                .HasMaxLength(50)
                .IsUnicode(false);
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
            entity.Property(e => e.Time)
                .HasMaxLength(100)
                .IsUnicode(false);
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
            entity.Property(e => e.TutorSequence).HasColumnName("tutor_sequence");

            entity.HasOne(d => d.Course).WithMany(p => p.Requests)
                .HasForeignKey(d => d.CourseId)
                .HasConstraintName("FK__Request__course___5FB337D6");

            entity.HasOne(d => d.RequestGroup).WithMany(p => p.Requests)
                .HasForeignKey(d => d.RequestGroupId)
                .HasConstraintName("FK_Request_RequestGroup");

            entity.HasOne(d => d.Student).WithMany(p => p.Requests)
                .HasForeignKey(d => d.StudentId)
                .HasConstraintName("FK__Request__student__5DCAEF64");

            entity.HasOne(d => d.StudyGroup).WithMany(p => p.Requests)
                .HasForeignKey(d => d.StudyGroupId)
                .HasConstraintName("FK_Request_Study_Group");

            entity.HasOne(d => d.Tutor).WithMany(p => p.Requests)
                .HasForeignKey(d => d.TutorId)
                .HasConstraintName("FK__Request__tutor_i__5EBF139D");
        });

        modelBuilder.Entity<RequestCoursePlan>(entity =>
        {
            entity.HasKey(e => e.PlanId).HasName("PK__Request___BE9F8F1D949AF30C");

            entity.ToTable("Request_Course_Plan");

            entity.HasIndex(e => e.RequestGroupId, "UQ__Request___30D47C28D307C790").IsUnique();

            entity.Property(e => e.PlanId).HasColumnName("plan_id");
            entity.Property(e => e.ApprovedByTutorId).HasColumnName("approved_by_tutor_id");
            entity.Property(e => e.ApprovedDate)
                .HasColumnType("datetime")
                .HasColumnName("approved_date");
            entity.Property(e => e.ClassDurationMinutes).HasColumnName("class_duration_minutes");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.OriginalClassesPerWeek).HasColumnName("original_classes_per_week");
            entity.Property(e => e.OriginalDurationWeeks).HasColumnName("original_duration_weeks");
            entity.Property(e => e.PlanType)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("plan_type");
            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
            entity.Property(e => e.RequestedClassesPerWeek).HasColumnName("requested_classes_per_week");
            entity.Property(e => e.RequestedDurationWeeks).HasColumnName("requested_duration_weeks");
            entity.Property(e => e.StartDate).HasColumnName("start_date");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Pending")
                .HasColumnName("status");
            entity.Property(e => e.TargetEndDate).HasColumnName("target_end_date");
            entity.Property(e => e.TotalClasses).HasColumnName("total_classes");
            entity.Property(e => e.TutorRemarks)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("tutor_remarks");

            entity.HasOne(d => d.ApprovedByTutor).WithMany(p => p.RequestCoursePlans)
                .HasForeignKey(d => d.ApprovedByTutorId)
                .HasConstraintName("FK_RequestCoursePlan_Tutor");

            entity.HasOne(d => d.RequestGroup).WithOne(p => p.RequestCoursePlan)
                .HasForeignKey<RequestCoursePlan>(d => d.RequestGroupId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Request_C__reque__43A1090D");
        });

        modelBuilder.Entity<RequestGroup>(entity =>
        {
            entity.HasKey(e => e.RequestGroupId).HasName("PK__Request___30D47C2981974292");

            entity.ToTable("Request_Group");

            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.CurrentRequestId).HasColumnName("current_request_id");
            entity.Property(e => e.Status)
                .HasMaxLength(30)
                .IsUnicode(false)
                .HasColumnName("status");
            entity.Property(e => e.StudentId).HasColumnName("student_id");

            entity.HasOne(d => d.Course).WithMany(p => p.RequestGroups)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Request_G__cours__51300E55");

            entity.HasOne(d => d.Student).WithMany(p => p.RequestGroups)
                .HasForeignKey(d => d.StudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Request_G__stude__503BEA1C");
        });

        modelBuilder.Entity<Schedule>(entity =>
        {
            entity.HasKey(e => e.ScheduleId).HasName("PK__Schedule__C46A8A6FEF990444");

            entity.ToTable("Schedule");

            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
            entity.Property(e => e.Day)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("day");
            entity.Property(e => e.EndDate).HasColumnName("end_date");
            entity.Property(e => e.StartDate).HasColumnName("start_date");
            entity.Property(e => e.Time)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("time");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
            entity.Property(e => e.Type)
                .HasMaxLength(50)
                .IsUnicode(false);

            entity.HasOne(d => d.Tutor).WithMany(p => p.Schedules)
                .HasForeignKey(d => d.TutorId)
                .HasConstraintName("FK__Schedule__tutor___5629CD9C");
        });

        modelBuilder.Entity<Student>(entity =>
        {
            entity.HasKey(e => e.StudentId).HasName("PK__Student__2A33069A6C1D77D6");

            entity.ToTable("Student");

            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.FatherCnic)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("Father_Cnic");
            entity.Property(e => e.FeeResponsibility)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("fee_responsibility");
            entity.Property(e => e.Location)
                .IsUnicode(false)
                .HasColumnName("location");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("status");
            entity.Property(e => e.UserId).HasColumnName("user_id");

            entity.HasOne(d => d.User).WithMany(p => p.Students)
                .HasForeignKey(d => d.UserId)
                .HasConstraintName("FK__Student__user_id__5165187F");
        });

        modelBuilder.Entity<StudentCourse>(entity =>
        {
            entity.HasKey(e => new { e.StudentId, e.CourseId })
                .HasName("PK__Student___D2C2E9E09DC4D622");

            entity.ToTable("Student_Course");

            entity.Property(e => e.StudentId)
                .HasColumnName("student_id");

            entity.Property(e => e.CourseId)
                .HasColumnName("course_id");

            entity.Property(e => e.Grade)
                .HasMaxLength(10)
                .IsUnicode(false)
                .HasColumnName("grade");

            entity.Property(e => e.PreferredLanguageId)
                .HasColumnName("preferred_language_id");

            // =========================================
            // STUDENT COURSE ENROLLMENT PLAN COLUMNS
            // =========================================

            entity.Property(e => e.SelectedPlanType)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("selected_plan_type");

            entity.Property(e => e.SelectedDurationWeeks)
                .HasColumnName("selected_duration_weeks");

            entity.Property(e => e.SelectedClassesPerWeek)
                .HasColumnName("selected_classes_per_week");

            entity.Property(e => e.SelectedTotalClasses)
                .HasColumnName("selected_total_classes");

            // =========================================
            // RELATIONSHIPS
            // =========================================

            entity.HasOne(d => d.Course)
                .WithMany(p => p.StudentCourses)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Student_C__cours__72C60C4A");

            entity.HasOne(d => d.PreferredLanguage)
                .WithMany(p => p.StudentCourses)
                .HasForeignKey(d => d.PreferredLanguageId)
                .HasConstraintName("FK_StudentCourse_Language");
        });

        modelBuilder.Entity<StudentCourseContent>(entity =>
        {
            entity.HasKey(e => e.ContentId).HasName("PK__Student___655FE5105D0E97CF");

            entity.ToTable("Student_Course_Content");

            entity.Property(e => e.ContentId).HasColumnName("content_id");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.Description)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("description");
            entity.Property(e => e.FileName)
                .HasMaxLength(255)
                .IsUnicode(false)
                .HasColumnName("file_name");
            entity.Property(e => e.FilePath)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("file_path");
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.Title)
                .HasMaxLength(150)
                .IsUnicode(false)
                .HasColumnName("title");
            entity.Property(e => e.UploadedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("uploaded_date");

            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseContents)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Student_C__cours__56E8E7AB");

            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseContents)
                .HasForeignKey(d => d.StudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Student_C__stude__55F4C372");
        });

        modelBuilder.Entity<StudentCourseFee>(entity =>
        {
            entity.HasKey(e => e.FeeId).HasName("PK__Student___A19C8AFB7090B923");

            entity.ToTable("Student_Course_Fee");

            entity.HasIndex(e => new { e.StudentId, e.TutorId, e.CourseId }, "UQ__Student___80B1FDBC799B4612").IsUnique();

            entity.Property(e => e.FeeId).HasColumnName("fee_id");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.FeeResponsibility)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Parent")
                .HasColumnName("fee_responsibility");
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.TotalFee)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("total_fee");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseFees)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Student_C__cours__22751F6C");

            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseFees)
                .HasForeignKey(d => d.StudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Student_C__stude__208CD6FA");

            entity.HasOne(d => d.Tutor).WithMany(p => p.StudentCourseFees)
                .HasForeignKey(d => d.TutorId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Student_C__tutor__2180FB33");
        });

        modelBuilder.Entity<StudentFriend>(entity =>
        {
            entity.HasKey(e => e.FriendshipId).HasName("PK__Student___BC802BCFF5EB167E");

            entity.ToTable("Student_Friend");

            entity.Property(e => e.FriendshipId).HasColumnName("friendship_id");
            entity.Property(e => e.AcceptedDate)
                .HasColumnType("datetime")
                .HasColumnName("accepted_date");
            entity.Property(e => e.FriendStudentId).HasColumnName("friend_student_id");
            entity.Property(e => e.RequestedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("requested_date");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Pending")
                .HasColumnName("status");
            entity.Property(e => e.StudentId).HasColumnName("student_id");

            entity.HasOne(d => d.FriendStudent).WithMany(p => p.StudentFriendFriendStudents)
                .HasForeignKey(d => d.FriendStudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Student_F__frien__72910220");

            entity.HasOne(d => d.Student).WithMany(p => p.StudentFriendStudents)
                .HasForeignKey(d => d.StudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Student_F__stude__719CDDE7");
        });

        modelBuilder.Entity<StudentSchedule>(entity =>
        {
            entity.HasKey(e => e.ScheduleId).HasName("PK__Student___C46A8A6FA77E8ECE");

            entity.ToTable("Student_Schedule");

            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
            entity.Property(e => e.Day)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("day");
            entity.Property(e => e.EndDate).HasColumnName("end_date");
            entity.Property(e => e.StartDate).HasColumnName("start_date");
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.Time)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("time");
            entity.Property(e => e.Type)
                .HasMaxLength(50)
                .IsUnicode(false);

            entity.HasOne(d => d.Student).WithMany(p => p.StudentSchedules)
                .HasForeignKey(d => d.StudentId)
                .HasConstraintName("FK__Student_S__stude__6D0D32F4");
        });

        modelBuilder.Entity<StudyGroup>(entity =>
        {
            entity.HasKey(e => e.StudyGroupId).HasName("PK__Study_Gr__2471BA04515DEE7C");

            entity.ToTable("Study_Group");

            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.CreatedByStudentId).HasColumnName("created_by_student_id");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.GroupName)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("group_name");
            entity.Property(e => e.MaxStudents)
                .HasDefaultValue(10)
                .HasColumnName("max_students");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Open")
                .HasColumnName("status");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

            entity.HasOne(d => d.Course).WithMany(p => p.StudyGroups)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Study_Gro__cours__7B264821");

            entity.HasOne(d => d.CreatedByStudent).WithMany(p => p.StudyGroups)
                .HasForeignKey(d => d.CreatedByStudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Study_Gro__creat__7A3223E8");

            entity.HasOne(d => d.Tutor).WithMany(p => p.StudyGroups)
                .HasForeignKey(d => d.TutorId)
                .HasConstraintName("FK__Study_Gro__tutor__7C1A6C5A");
        });

        modelBuilder.Entity<StudyGroupInvitation>(entity =>
        {
            entity.HasKey(e => e.InvitationId).HasName("PK__Study_Gr__94B74D7CA40D19B2");

            entity.ToTable("Study_Group_Invitation");

            entity.Property(e => e.InvitationId).HasColumnName("invitation_id");
            entity.Property(e => e.InvitationDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("invitation_date");
            entity.Property(e => e.InvitedByStudentId).HasColumnName("invited_by_student_id");
            entity.Property(e => e.InvitedStudentId).HasColumnName("invited_student_id");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Pending")
                .HasColumnName("status");
            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

            entity.HasOne(d => d.InvitedByStudent).WithMany(p => p.StudyGroupInvitationInvitedByStudents)
                .HasForeignKey(d => d.InvitedByStudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Study_Gro__invit__2057CCD0");

            entity.HasOne(d => d.InvitedStudent).WithMany(p => p.StudyGroupInvitationInvitedStudents)
                .HasForeignKey(d => d.InvitedStudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Study_Gro__invit__1F63A897");

            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupInvitations)
                .HasForeignKey(d => d.StudyGroupId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Study_Gro__study__1E6F845E");
        });

        modelBuilder.Entity<StudyGroupMember>(entity =>
        {
            entity.HasKey(e => e.GroupMemberId).HasName("PK__Study_Gr__F3C66B8C02A9B3E4");

            entity.ToTable("Study_Group_Member");

            entity.HasIndex(e => new { e.StudyGroupId, e.StudentId }, "UQ__Study_Gr__96D28A6CDBC8BD28").IsUnique();

            entity.Property(e => e.GroupMemberId).HasColumnName("group_member_id");
            entity.Property(e => e.JoinedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("joined_date");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Active")
                .HasColumnName("status");
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

            entity.HasOne(d => d.Student).WithMany(p => p.StudyGroupMembers)
                .HasForeignKey(d => d.StudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Study_Gro__stude__04AFB25B");

            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupMembers)
                .HasForeignKey(d => d.StudyGroupId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Study_Gro__study__03BB8E22");
        });

        modelBuilder.Entity<Tutor>(entity =>
        {
            entity.HasKey(e => e.TutorId).HasName("PK__Tutor__50DE5D0142BF8F72");

            entity.ToTable("Tutor");

            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
            entity.Property(e => e.Experience).HasColumnName("experience");
            entity.Property(e => e.Location)
                .IsUnicode(false)
                .HasColumnName("location");
            entity.Property(e => e.Qualification)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("qualification");
            entity.Property(e => e.Radius).HasColumnName("radius");
            entity.Property(e => e.Status)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("status");
            entity.Property(e => e.TeachingMode)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("teaching_mode");
            entity.Property(e => e.UserId).HasColumnName("user_id");

            entity.HasOne(d => d.User).WithMany(p => p.Tutors)
                .HasForeignKey(d => d.UserId)
                .HasConstraintName("FK__Tutor__user_id__4E88ABD4");
        });

        modelBuilder.Entity<TutorCourse>(entity =>
        {
            entity.HasKey(e => new { e.TutorId, e.CourseId }).HasName("PK__Tutor_Co__A82FB27BA4857372");

            entity.ToTable("Tutor_Course");

            entity.HasIndex(e => e.GradeVerificationStatus, "IX_TutorCourse_Verification");

            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.CompletedDate)
                .HasColumnType("datetime")
                .HasColumnName("completed_date");
            entity.Property(e => e.Grade)
                .HasMaxLength(10)
                .IsUnicode(false)
                .HasColumnName("grade");
            entity.Property(e => e.GradeVerificationStatus)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Pending")
                .HasColumnName("grade_verification_status");
            entity.Property(e => e.Institute)
                .HasMaxLength(150)
                .IsUnicode(false)
                .HasColumnName("institute");
            entity.Property(e => e.IsCompleted).HasColumnName("is_completed");
            entity.Property(e => e.LabCompleted).HasColumnName("lab_completed");
            entity.Property(e => e.VerificationRemarks)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("verification_remarks");
            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
            entity.Property(e => e.VerifiedDate)
                .HasColumnType("datetime")
                .HasColumnName("verified_date");

            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourses)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Tutor_Cou__cours__59FA5E80");

            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourses)
                .HasForeignKey(d => d.TutorId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Tutor_Cou__tutor__59063A47");

            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourses)
                .HasForeignKey(d => d.VerifiedBy)
                .HasConstraintName("FK_TutorCourse_VerifiedBy");
        });

        modelBuilder.Entity<TutorCourseEvidence>(entity =>
        {
            entity.HasKey(e => e.EvidenceId).HasName("PK__Tutor_Co__C59A788E1101AD43");

            entity.ToTable("Tutor_Course_Evidence");

            entity.HasIndex(e => e.VerificationStatus, "IX_CourseEvidence_Status");

            entity.Property(e => e.EvidenceId).HasColumnName("evidence_id");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.EvidenceType)
                .HasMaxLength(30)
                .IsUnicode(false)
                .HasColumnName("evidence_type");
            entity.Property(e => e.FileName)
                .HasMaxLength(255)
                .IsUnicode(false)
                .HasColumnName("file_name");
            entity.Property(e => e.FilePath)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("file_path");
            entity.Property(e => e.Remarks)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("remarks");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
            entity.Property(e => e.UploadedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("uploaded_date");
            entity.Property(e => e.VerificationStatus)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Pending")
                .HasColumnName("verification_status");
            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
            entity.Property(e => e.VerifiedDate)
                .HasColumnType("datetime")
                .HasColumnName("verified_date");

            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourseEvidences)
                .HasForeignKey(d => d.VerifiedBy)
                .HasConstraintName("FK__Tutor_Cou__verif__2F9A1060");

            entity.HasOne(d => d.TutorCourse).WithMany(p => p.TutorCourseEvidences)
                .HasForeignKey(d => new { d.TutorId, d.CourseId })
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Tutor_Course_Evi__2EA5EC27");
        });

        modelBuilder.Entity<TutorCourseRate>(entity =>
        {
            entity.HasKey(e => e.RateId).HasName("PK__Tutor_Co__75920B42B74529C1");

            entity.ToTable("Tutor_Course_Rate");

            entity.Property(e => e.RateId).HasColumnName("rate_id");
            entity.Property(e => e.AdminSetMaxHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("admin_set_max_hourly_rate");
            entity.Property(e => e.AdminSetMinHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("admin_set_min_hourly_rate");
            entity.Property(e => e.VisitingAdminSetMinHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("visiting_admin_set_min_hourly_rate");
            entity.Property(e => e.VisitingAdminSetMaxHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("visiting_admin_set_max_hourly_rate");
            entity.Property(e => e.NonVisitingAdminSetMinHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("non_visiting_admin_set_min_hourly_rate");
            entity.Property(e => e.NonVisitingAdminSetMaxHourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("non_visiting_admin_set_max_hourly_rate");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.HourlyRate)
                .HasColumnType("decimal(10, 2)")
                .HasColumnName("hourly_rate");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourseRates)
                .HasForeignKey(d => d.CourseId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Tutor_Cou__cours__1BC821DD");

            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourseRates)
                .HasForeignKey(d => d.TutorId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Tutor_Cou__tutor__1AD3FDA4");
        });

        modelBuilder.Entity<TutorPreviousTeacher>(entity =>
        {
            entity.HasKey(e => e.PreviousTeacherId).HasName("PK__Tutor_Pr__E6BA194949C9F9DB");

            entity.ToTable("Tutor_Previous_Teacher");

            entity.HasIndex(e => e.TeacherName, "IX_PreviousTeacher_Name");

            entity.Property(e => e.PreviousTeacherId).HasColumnName("previous_teacher_id");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");
            entity.Property(e => e.Description)
                .HasMaxLength(500)
                .IsUnicode(false)
                .HasColumnName("description");
            entity.Property(e => e.Institute)
                .HasMaxLength(150)
                .IsUnicode(false)
                .HasColumnName("institute");
            entity.Property(e => e.StudyYear).HasColumnName("study_year");
            entity.Property(e => e.TeacherName)
                .HasMaxLength(150)
                .IsUnicode(false)
                .HasColumnName("teacher_name");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

            entity.HasOne(d => d.Course).WithMany(p => p.TutorPreviousTeachers)
                .HasForeignKey(d => d.CourseId)
                .HasConstraintName("FK__Tutor_Pre__cours__29E1370A");

            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorPreviousTeachers)
                .HasForeignKey(d => d.TutorId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK__Tutor_Pre__tutor__28ED12D1");
        });

        modelBuilder.Entity<User>(entity =>
        {
            entity.HasKey(e => e.UserId).HasName("PK__Users__B9BE370FAAD384A7");

            entity.HasIndex(e => e.Email, "UQ__Users__AB6E6164B2DCE846").IsUnique();

            entity.Property(e => e.UserId).HasColumnName("user_id");
            entity.Property(e => e.Cnic)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("cnic");
            entity.Property(e => e.Email)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("email");
            entity.Property(e => e.FullName)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("full_name");
            entity.Property(e => e.Password)
                .HasMaxLength(100)
                .IsUnicode(false)
                .HasColumnName("password");
            entity.Property(e => e.Phone)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("phone");
            entity.Property(e => e.Role)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("role");

            entity.Property(e => e.AccountStatus)
               .HasMaxLength(20)
               .IsUnicode(false)
               .HasDefaultValue("Active")
               .HasColumnName("account_status");

            entity.Property(e => e.AccountStatusChangedAt)
                .HasColumnType("datetime2(0)")
                .HasDefaultValueSql("(sysutcdatetime())")
                .HasColumnName("account_status_changed_at");
        });

        modelBuilder.Entity<RequestSlot>(entity =>
        {
            entity.ToTable("Request_Slot");

            entity.HasKey(e => e.RequestSlotId);

            entity.Property(e => e.RequestSlotId)
                .HasColumnName("request_slot_id");

            entity.Property(e => e.RequestId)
                .HasColumnName("request_id");

            entity.Property(e => e.Day)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("day");

            entity.Property(e => e.StartTime)
                .HasColumnType("time")
                .HasColumnName("start_time");

            entity.Property(e => e.EndTime)
                .HasColumnType("time")
                .HasColumnName("end_time");

            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(GETDATE())")
                .HasColumnName("created_date");

            entity.HasOne(e => e.Request)
                .WithMany()
                .HasForeignKey(e => e.RequestId);
        });

        modelBuilder.Entity<TutorCourseProgrammingLanguage>(entity =>
        {
            entity.ToTable("Tutor_Course_Programming_Language");

            // Composite Primary Key
            entity.HasKey(x => new
            {
                x.TutorId,
                x.CourseId,
                x.LanguageId
            });

            entity.Property(x => x.TutorId)
                .HasColumnName("tutor_id");

            entity.Property(x => x.CourseId)
                .HasColumnName("course_id");

            entity.Property(x => x.LanguageId)
                .HasColumnName("language_id");

            // Relationship with TutorCourse
            entity.HasOne(x => x.TutorCourse)
                .WithMany()
                .HasForeignKey(x => new
                {
                    x.TutorId,
                    x.CourseId
                });

            // Relationship with ProgrammingLanguage
            entity.HasOne(x => x.Language)
                .WithMany()
                .HasForeignKey(x => x.LanguageId);
        });

        modelBuilder.Entity<CourseLeaveSettlement>(entity =>
        {
            entity.ToTable("Course_Leave_Settlement");
            entity.HasKey(e => e.SettlementId).HasName("PK_Course_Leave_Settlement");

            entity.HasIndex(e => e.RequestGroupId, "UX_CourseLeave_RequestGroup").IsUnique();

            entity.Property(e => e.SettlementId)
                .ValueGeneratedOnAdd()
                .HasColumnName("settlement_id");
            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
            entity.Property(e => e.FeeId).HasColumnName("fee_id");
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
            entity.Property(e => e.CourseId).HasColumnName("course_id");
            entity.Property(e => e.InitiatedByUserId).HasColumnName("initiated_by_user_id");
            entity.Property(e => e.InitiatedByRole)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasColumnName("initiated_by_role");
            entity.Property(e => e.CompletedClassCount).HasColumnName("completed_class_count");
            entity.Property(e => e.CompletedHours)
                .HasPrecision(10, 2)
                .HasColumnName("completed_hours");
            entity.Property(e => e.HourlyRate)
                .HasPrecision(10, 2)
                .HasColumnName("hourly_rate");
            entity.Property(e => e.PayableAmount)
                .HasPrecision(10, 2)
                .HasColumnName("payable_amount");
            entity.Property(e => e.CreatedDate)
                .HasColumnType("datetime2(0)")
                .HasColumnName("created_date");

            entity.HasOne<RequestGroup>()
                .WithMany()
                .HasForeignKey(e => e.RequestGroupId)
                .OnDelete(DeleteBehavior.NoAction)
                .HasConstraintName("FK_CourseLeave_RequestGroup");
            entity.HasOne<StudentCourseFee>()
                .WithMany()
                .HasForeignKey(e => e.FeeId)
                .OnDelete(DeleteBehavior.NoAction)
                .HasConstraintName("FK_CourseLeave_Fee");
            entity.HasOne<Course>()
                .WithMany()
                .HasForeignKey(e => e.CourseId)
                .OnDelete(DeleteBehavior.NoAction)
                .HasConstraintName("FK_CourseLeave_Course");
            entity.HasOne<Student>()
                .WithMany()
                .HasForeignKey(e => e.StudentId)
                .OnDelete(DeleteBehavior.NoAction)
                .HasConstraintName("FK_CourseLeave_Student");
            entity.HasOne<Tutor>()
                .WithMany()
                .HasForeignKey(e => e.TutorId)
                .OnDelete(DeleteBehavior.NoAction)
                .HasConstraintName("FK_CourseLeave_Tutor");
            entity.HasOne<User>()
                .WithMany()
                .HasForeignKey(e => e.InitiatedByUserId)
                .OnDelete(DeleteBehavior.NoAction)
                .HasConstraintName("FK_CourseLeave_User");
        });

        modelBuilder.Entity<Complaint>(entity =>
        {
            entity.ToTable("Complaint", table =>
            {
                table.HasCheckConstraint("CK_Complaint_Status", "[status] IN ('Pending','UnderReview','Resolved','Rejected')");
                table.HasCheckConstraint("CK_Complaint_NoSelfComplaint", "[complainant_user_id] <> [accused_user_id]");
                table.HasCheckConstraint("CK_Complaint_Reason", "[complaint_reason] IN ('Misbehavior / Misconduct','Unprofessional Behavior','Payment Issues','Attendance Issues','Harassment / Inappropriate Behavior','Violation of Terms and Conditions','Communication Issues','Other')");
                table.HasCheckConstraint("CK_Complaint_OtherReason", "([complaint_reason] <> 'Other' AND [other_reason] IS NULL) OR ([complaint_reason] = 'Other' AND [other_reason] IS NOT NULL AND LEN(LTRIM(RTRIM([other_reason]))) > 0)");
            });
            entity.HasKey(e => e.ComplaintId).HasName("PK_Complaint");
            entity.HasIndex(e => new { e.ComplainantUserId, e.CreatedAt }, "IX_Complaint_Complainant_CreatedAt");
            entity.HasIndex(e => new { e.Status, e.CreatedAt }, "IX_Complaint_Status_CreatedAt");
            entity.HasIndex(e => new { e.AccusedUserId, e.CreatedAt }, "IX_Complaint_Accused_CreatedAt");
            entity.HasIndex(e => e.RelatedRequestId, "IX_Complaint_RelatedRequestId");
            entity.HasIndex(e => new { e.ComplainantUserId, e.AccusedUserId, e.RelatedRequestId, e.CreatedAt }, "IX_Complaint_DuplicateCheck");

            entity.Property(e => e.ComplaintId).ValueGeneratedOnAdd().HasColumnName("complaint_id");
            entity.Property(e => e.ComplainantUserId).HasColumnName("complainant_user_id");
            entity.Property(e => e.AccusedUserId).HasColumnName("accused_user_id");
            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
            entity.Property(e => e.ComplaintReason).HasMaxLength(80).IsUnicode(false).HasColumnName("complaint_reason");
            entity.Property(e => e.OtherReason).HasMaxLength(200).HasColumnName("other_reason");
            entity.Property(e => e.ComplaintDescription).HasMaxLength(4000).HasColumnName("complaint_description");
            entity.Property(e => e.Status).HasMaxLength(20).IsUnicode(false).HasDefaultValue("Pending").HasColumnName("status");
            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
            entity.Property(e => e.ReviewedByUserId).HasColumnName("reviewed_by_user_id");
            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
            entity.Property(e => e.UpdatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("updated_at");
            entity.Property(e => e.ResolvedAt).HasColumnType("datetime2(0)").HasColumnName("resolved_at");

            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ComplainantUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Complainant");
            entity.HasOne<User>().WithMany().HasForeignKey(e => e.AccusedUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Accused");
            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ReviewedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Reviewer");
            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Request");
        });

        modelBuilder.Entity<ComplaintStatusHistory>(entity =>
        {
            entity.ToTable("Complaint_Status_History", table =>
            {
                table.HasCheckConstraint("CK_ComplaintHistory_NewStatus", "[new_status] IN ('Pending','UnderReview','Resolved','Rejected')");
                table.HasCheckConstraint("CK_ComplaintHistory_PreviousStatus", "[previous_status] IS NULL OR [previous_status] IN ('Pending','UnderReview','Resolved','Rejected')");
                table.HasCheckConstraint("CK_ComplaintHistory_ActorRole", "[changed_by_role] IN ('Student','Tutor','Admin')");
            });
            entity.HasKey(e => e.ComplaintStatusHistoryId).HasName("PK_Complaint_Status_History");
            entity.HasIndex(e => new { e.ComplaintId, e.CreatedAt }, "IX_Complaint_Status_History_Complaint_CreatedAt");
            entity.Property(e => e.ComplaintStatusHistoryId).ValueGeneratedOnAdd().HasColumnName("complaint_status_history_id");
            entity.Property(e => e.ComplaintId).HasColumnName("complaint_id");
            entity.Property(e => e.PreviousStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("previous_status");
            entity.Property(e => e.NewStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("new_status");
            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
            entity.Property(e => e.ChangedByUserId).HasColumnName("changed_by_user_id");
            entity.Property(e => e.ChangedByRole).HasMaxLength(20).IsUnicode(false).HasColumnName("changed_by_role");
            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
            entity.HasOne<Complaint>().WithMany().HasForeignKey(e => e.ComplaintId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_Complaint");
            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ChangedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_User");
        });

        modelBuilder.Entity<AccountRestoreRequest>(entity =>
        {
            entity.ToTable("Account_Restore_Request");

            entity.HasKey(e => e.RestoreRequestId)
                .HasName("PK_Account_Restore_Request");

            entity.HasIndex(e => e.UserId, "UX_RestoreRequest_OnePendingPerUser")
                .IsUnique()
                .HasFilter("[request_status] = 'Pending'");

            entity.Property(e => e.RestoreRequestId)
                .HasColumnName("restore_request_id");

            entity.Property(e => e.UserId)
                .HasColumnName("user_id");

            entity.Property(e => e.RequestMessage)
                .HasMaxLength(1000)
                .HasColumnName("request_message");

            entity.Property(e => e.RequestStatus)
                .HasMaxLength(20)
                .IsUnicode(false)
                .HasDefaultValue("Pending")
                .HasColumnName("request_status");

            entity.Property(e => e.RequestedAt)
                .HasColumnType("datetime2(0)")
                .HasDefaultValueSql("(sysutcdatetime())")
                .HasColumnName("requested_at");

            entity.Property(e => e.ReviewedByUserId)
                .HasColumnName("reviewed_by_user_id");

            entity.Property(e => e.ReviewedAt)
                .HasColumnType("datetime2(0)")
                .HasColumnName("reviewed_at");

            entity.Property(e => e.AdminRemarks)
                .HasMaxLength(1000)
                .HasColumnName("admin_remarks");

            entity.HasOne(e => e.User)
                .WithMany(u => u.AccountRestoreRequests)
                .HasForeignKey(e => e.UserId)
                .OnDelete(DeleteBehavior.NoAction)
                .HasConstraintName("FK_RestoreRequest_User");

            entity.HasOne(e => e.ReviewedByUser)
                .WithMany(u => u.AccountRestoreRequestsReviewed)
                .HasForeignKey(e => e.ReviewedByUserId)
                .OnDelete(DeleteBehavior.NoAction)
                .HasConstraintName("FK_RestoreRequest_Reviewer");
        });

        modelBuilder.Entity<Notification>(entity =>
        {
            entity.ToTable("Notification", table =>
            {
                table.HasCheckConstraint("CK_Notification_Type", "[notification_type] IN ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder','ClassRescheduled','PaymentRecorded','PaymentConfirmed')");
                table.HasCheckConstraint("CK_Notification_ReadAt", "([is_read] = 0 AND [read_at] IS NULL) OR ([is_read] = 1 AND [read_at] IS NOT NULL)");
            });
            entity.HasKey(e => e.NotificationId).HasName("PK_Notification");
            entity.HasIndex(e => new { e.UserId, e.DedupeKey }, "UX_Notification_User_Dedupe").IsUnique();
            entity.HasIndex(e => new { e.UserId, e.IsRead, e.CreatedAt }, "IX_Notification_User_Read_Created");
            entity.HasIndex(e => e.CreatedAt, "IX_Notification_CreatedAt");
            entity.Property(e => e.NotificationId).ValueGeneratedOnAdd().HasColumnName("notification_id");
            entity.Property(e => e.UserId).HasColumnName("user_id");
            entity.Property(e => e.NotificationType).HasMaxLength(40).IsUnicode(false).HasColumnName("notification_type");
            entity.Property(e => e.Title).HasMaxLength(160).HasColumnName("title");
            entity.Property(e => e.Message).HasMaxLength(1000).HasColumnName("message");
            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
            entity.Property(e => e.RelatedPaymentId).HasColumnName("related_payment_id");
            entity.Property(e => e.RelatedClassId).HasColumnName("related_class_id");
            entity.Property(e => e.IsRead).HasDefaultValue(false).HasColumnName("is_read");
            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
            entity.Property(e => e.ReadAt).HasColumnType("datetime2(0)").HasColumnName("read_at");
            entity.Property(e => e.DedupeKey).HasMaxLength(200).IsUnicode(false).HasColumnName("dedupe_key");
            entity.Property(e => e.ActionRoute).HasMaxLength(80).IsUnicode(false).HasColumnName("action_route");
            entity.Property(e => e.ActionId).HasColumnName("action_id");
            entity.HasOne<User>().WithMany().HasForeignKey(e => e.UserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_User");
            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Request");
            entity.HasOne<Payment>().WithMany().HasForeignKey(e => e.RelatedPaymentId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Payment");
            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedClassId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_ClassRequest");
        });


        // ==========================================================
        // Student_Favourite_Tutor
        // Created by Migration_Student_Favourite_Tutor.sql.
        // One row per "student saved this tutor as a favourite".
        // (student_id, tutor_id) is UNIQUE -> no duplicate favourites.
        // ==========================================================
        modelBuilder.Entity<StudentFavouriteTutor>(entity =>
        {
            entity.HasKey(e => e.FavouriteId).HasName("PK_Student_Favourite_Tutor");

            entity.ToTable("Student_Favourite_Tutor");

            entity.HasIndex(e => new { e.StudentId, e.TutorId }, "UQ_Student_Favourite_Tutor_Student_Tutor").IsUnique();

            entity.Property(e => e.FavouriteId).HasColumnName("favourite_id");
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
            entity.Property(e => e.CreatedDate)
                .HasDefaultValueSql("(getdate())")
                .HasColumnType("datetime")
                .HasColumnName("created_date");

            entity.HasOne(d => d.Student).WithMany(p => p.StudentFavouriteTutors)
                .HasForeignKey(d => d.StudentId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK_Student_Favourite_Tutor_Student");

            entity.HasOne(d => d.Tutor).WithMany(p => p.FavouritedByStudents)
                .HasForeignKey(d => d.TutorId)
                .OnDelete(DeleteBehavior.ClientSetNull)
                .HasConstraintName("FK_Student_Favourite_Tutor_Tutor");
        });

        modelBuilder.Entity<ChatMessage>(entity =>
        {
            entity.ToTable("ChatMessage", table =>
            {
                table.HasCheckConstraint("CK_ChatMessage_NotSelf", "[sender_user_id] <> [receiver_user_id]");
                table.HasCheckConstraint("CK_ChatMessage_TextNotEmpty", "LEN(LTRIM(RTRIM([message_text]))) > 0");
                table.HasCheckConstraint("CK_ChatMessage_ReadAt", "([is_read] = 0 AND [read_at] IS NULL) OR ([is_read] = 1 AND [read_at] IS NOT NULL)");
            });
            entity.HasKey(e => e.MessageId).HasName("PK_ChatMessage");
            entity.Property(e => e.MessageId).ValueGeneratedOnAdd().HasColumnName("message_id");
            entity.Property(e => e.StudentId).HasColumnName("student_id");
            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
            entity.Property(e => e.SenderUserId).HasColumnName("sender_user_id");
            entity.Property(e => e.ReceiverUserId).HasColumnName("receiver_user_id");
            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
            entity.Property(e => e.MessageText).HasMaxLength(2000).HasColumnName("message_text");
            entity.Property(e => e.SentAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("sent_at");
            entity.Property(e => e.IsRead).HasDefaultValue(false).HasColumnName("is_read");
            entity.Property(e => e.ReadAt).HasColumnType("datetime2(0)").HasColumnName("read_at");
            entity.HasIndex(e => new { e.StudentId, e.TutorId, e.SentAt, e.MessageId }, "IX_ChatMessage_Conversation");
            entity.HasIndex(e => new { e.ReceiverUserId, e.IsRead, e.SentAt }, "IX_ChatMessage_Receiver_Unread");
            entity.HasIndex(e => new { e.SenderUserId, e.SentAt }, "IX_ChatMessage_Sender");
            entity.HasOne<User>().WithMany().HasForeignKey(e => e.SenderUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Sender");
            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ReceiverUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Receiver");
            entity.HasOne<Student>().WithMany().HasForeignKey(e => e.StudentId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Student");
            entity.HasOne<Tutor>().WithMany().HasForeignKey(e => e.TutorId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Tutor");
            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Request");
        });

        OnModelCreatingPartial(modelBuilder);
    }

    partial void OnModelCreatingPartial(ModelBuilder modelBuilder);
}



























































//using System;
//using System.Collections.Generic;
//using Microsoft.EntityFrameworkCore;

//namespace HouseofTutorAPI.Models;

//public partial class HouseofTutorContext : DbContext
//{
//    public HouseofTutorContext()
//    {
//    }

//    public HouseofTutorContext(DbContextOptions<HouseofTutorContext> options)
//        : base(options)
//    {
//    }

//    public virtual DbSet<Course> Courses { get; set; }

//    public virtual DbSet<CourseCode> CourseCodes { get; set; }

//    public virtual DbSet<CoursePlanSession> CoursePlanSessions { get; set; }

//    public virtual DbSet<CourseLeaveSettlement> CourseLeaveSettlements { get; set; }

//    public virtual DbSet<Complaint> Complaints { get; set; }

//    public virtual DbSet<ComplaintStatusHistory> ComplaintStatusHistories { get; set; }

//    public virtual DbSet<Feedback> Feedbacks { get; set; }

//    public virtual DbSet<LtRoom> LtRooms { get; set; }

//    public virtual DbSet<LtRoomBooking> LtRoomBookings { get; set; }

//    public virtual DbSet<LtRoomSchedule> LtRoomSchedules { get; set; }

//    public virtual DbSet<Payment> Payments { get; set; }

//    public virtual DbSet<ProgrammingLanguage> ProgrammingLanguages { get; set; }

//    public virtual DbSet<Request> Requests { get; set; }

//    public virtual DbSet<ClassCancellationRequest> ClassCancellationRequests { get; set; }

//    public virtual DbSet<RequestCoursePlan> RequestCoursePlans { get; set; }

//    public virtual DbSet<RequestGroup> RequestGroups { get; set; }

//    public virtual DbSet<Schedule> Schedules { get; set; }

//    public virtual DbSet<Student> Students { get; set; }

//    public virtual DbSet<StudentCourse> StudentCourses { get; set; }

//    public virtual DbSet<StudentCourseContent> StudentCourseContents { get; set; }

//    public virtual DbSet<StudentCourseFee> StudentCourseFees { get; set; }

//    public virtual DbSet<StudentFriend> StudentFriends { get; set; }

//    public virtual DbSet<StudentFavouriteTutor> StudentFavouriteTutors { get; set; }

//    public virtual DbSet<StudentSchedule> StudentSchedules { get; set; }

//    public virtual DbSet<StudyGroup> StudyGroups { get; set; }

//    public virtual DbSet<StudyGroupInvitation> StudyGroupInvitations { get; set; }

//    public virtual DbSet<StudyGroupMember> StudyGroupMembers { get; set; }

//    public virtual DbSet<Tutor> Tutors { get; set; }

//    public virtual DbSet<TutorCourse> TutorCourses { get; set; }

//    public virtual DbSet<TutorCourseEvidence> TutorCourseEvidences { get; set; }

//    public virtual DbSet<TutorCourseRate> TutorCourseRates { get; set; }

//    public virtual DbSet<TutorPreviousTeacher> TutorPreviousTeachers { get; set; }

//    public virtual DbSet<TutorCourseProgrammingLanguage> TutorCourseProgrammingLanguages { get; set; }

//    public virtual DbSet<AccountRestoreRequest> AccountRestoreRequests { get; set; } = null!;
//    public DbSet<RequestSlot> RequestSlots { get; set; }

//    public virtual DbSet<ClassReminder> ClassReminders { get; set; } = null!;

//    public virtual DbSet<Notification> Notifications { get; set; }

//    public virtual DbSet<ChatMessage> ChatMessages { get; set; }

//    public virtual DbSet<ParentStudent> ParentStudents { get; set; }

//    public virtual DbSet<TutorPaymentAccount> TutorPaymentAccounts { get; set; }

//    public virtual DbSet<User> Users { get; set; }

//    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder) { }

//    protected override void OnModelCreating(ModelBuilder modelBuilder)
//    {
//        //modelBuilder.Entity<Course>(entity =>
//        //{
//        //    entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AEB9F1622F");

//        //    entity.ToTable("Course");

//        //    entity.Property(e => e.CourseId).HasColumnName("course_id");
//        //    entity.Property(e => e.AdminSetMaxHourlyRate)
//        //        .HasColumnType("decimal(10, 2)")
//        //        .HasColumnName("admin_set_max_hourly_rate");
//        //    entity.Property(e => e.AdminSetMinHourlyRate)
//        //        .HasColumnType("decimal(10, 2)")
//        //        .HasColumnName("admin_set_min_hourly_rate");
//        //    entity.Property(e => e.CourseTitle)
//        //        .HasMaxLength(100)
//        //        .IsUnicode(false)
//        //        .HasColumnName("course_title");
//        //    entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
//        //    entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
//        //    entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
//        //    entity.Property(e => e.TotalStandardClasses)
//        //        .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
//        //        .HasColumnName("total_standard_classes");
//        //});


//        modelBuilder.Entity<Course>(entity =>
//        {
//            entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AE155F5DF4");

//            entity.ToTable("Course");

//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.AdminSetMaxHourlyRate)
//                .HasColumnType("decimal(10, 2)")
//                .HasColumnName("admin_set_max_hourly_rate");
//            entity.Property(e => e.AdminSetMinHourlyRate)
//                .HasColumnType("decimal(10, 2)")
//                .HasColumnName("admin_set_min_hourly_rate");
//            entity.Property(e => e.CourseTitle)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("course_title");
//            entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
//            entity.Property(e => e.IsProgramming).HasColumnName("is_programming");
//            entity.Property(e => e.ProgrammingLanguage)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("programming_language");
//            entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
//            entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
//            entity.Property(e => e.TotalStandardClasses)
//                .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
//                .HasColumnName("total_standard_classes");
//        });

//        modelBuilder.Entity<CourseCode>(entity =>
//        {
//            entity.HasKey(e => e.CourseCodeId).HasName("PK__Course_C__ED853DAC522565D9");

//            entity.ToTable("Course_Code");

//            entity.HasIndex(e => e.CourseCode1, "IX_CourseCode_Code");

//            entity.HasIndex(e => new { e.Institute, e.CourseCode1, e.Program }, "UQ_Course_Code").IsUnique();

//            entity.Property(e => e.CourseCodeId).HasColumnName("course_code_id");
//            entity.Property(e => e.CourseCode1)
//                .HasMaxLength(50)
//                .IsUnicode(false)
//                .HasColumnName("course_code");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.Description)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("description");
//            entity.Property(e => e.Institute)
//                .HasMaxLength(150)
//                .IsUnicode(false)
//                .HasColumnName("institute");
//            entity.Property(e => e.Program)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("program");

//            entity.HasOne(d => d.Course).WithMany(p => p.CourseCodes)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Course_Co__cours__3DE82FB7");
//        });

//        modelBuilder.Entity<CoursePlanSession>(entity =>
//        {
//            entity.HasKey(e => e.SessionId).HasName("PK__Course_P__69B13FDCE707B46D");

//            entity.ToTable("Course_Plan_Session");

//            entity.HasIndex(e => new { e.PlanId, e.ClassNumber }, "UQ__Course_P__35AC26BE9344BB0B").IsUnique();

//            entity.Property(e => e.SessionId).HasColumnName("session_id");
//            entity.Property(e => e.ClassDate).HasColumnName("class_date");
//            entity.Property(e => e.ClassNumber).HasColumnName("class_number");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.EndTime).HasColumnName("end_time");
//            entity.Property(e => e.PlanId).HasColumnName("plan_id");
//            entity.Property(e => e.StartTime).HasColumnName("start_time");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Scheduled")
//                .HasColumnName("status");
//            entity.Property(e => e.WeekNumber).HasColumnName("week_number");

//            entity.HasOne(d => d.Plan).WithMany(p => p.CoursePlanSessions)
//                .HasForeignKey(d => d.PlanId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Course_Pl__plan___51EF2864");
//        });

//        modelBuilder.Entity<Feedback>(entity =>
//        {
//            entity.HasKey(e => e.FeedbackId).HasName("PK__Feedback__7A6B2B8C35A2CDED");

//            entity.ToTable("Feedback");

//            entity.Property(e => e.FeedbackId).HasColumnName("feedback_id");
//            entity.Property(e => e.Comment)
//                .HasMaxLength(255)
//                .IsUnicode(false)
//                .HasColumnName("comment");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.FeedbackBy)
//                .HasMaxLength(20)
//                .HasColumnName("feedback_by");
//            entity.Property(e => e.FeedbackDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("feedback_date");
//            entity.Property(e => e.Rating).HasColumnName("rating");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//            entity.HasOne(d => d.Course).WithMany(p => p.Feedbacks)
//                .HasForeignKey(d => d.CourseId)
//                .HasConstraintName("FK__Feedback__course__66603565");

//            entity.HasOne(d => d.Student).WithMany(p => p.Feedbacks)
//                .HasForeignKey(d => d.StudentId)
//                .HasConstraintName("FK__Feedback__studen__6477ECF3");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.Feedbacks)
//                .HasForeignKey(d => d.TutorId)
//                .HasConstraintName("FK__Feedback__tutor___656C112C");
//        });

//        modelBuilder.Entity<LtRoom>(entity =>
//        {
//            entity.HasKey(e => e.LtRoomId).HasName("PK__LT_Room__C7493DA17983D96F");

//            entity.ToTable("LT_Room");

//            entity.HasIndex(e => e.RoomName, "UQ__LT_Room__1B7D99CD7085811F").IsUnique();

//            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
//            entity.Property(e => e.Capacity)
//                .HasDefaultValue(3)
//                .HasColumnName("capacity");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.RoomName)
//                .HasMaxLength(50)
//                .IsUnicode(false)
//                .HasColumnName("room_name");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Active")
//                .HasColumnName("status");
//        });

//        modelBuilder.Entity<LtRoomBooking>(entity =>
//        {
//            entity.HasKey(e => e.LtBookingId).HasName("PK__LT_Room___4ECCAA7FB90BA073");

//            entity.ToTable("LT_Room_Booking");

//            entity.Property(e => e.LtBookingId).HasColumnName("lt_booking_id");
//            entity.Property(e => e.ClassDate).HasColumnName("class_date");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.Day)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("day");
//            entity.Property(e => e.EndTime).HasColumnName("end_time");
//            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
//            entity.Property(e => e.StartTime).HasColumnName("start_time");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Booked")
//                .HasColumnName("status");
//            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//            entity.HasOne(d => d.Course).WithMany(p => p.LtRoomBookings)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__LT_Room_B__cours__0C50D423");

//            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomBookings)
//                .HasForeignKey(d => d.LtRoomId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__LT_Room_B__lt_ro__0A688BB1");

//            entity.HasOne(d => d.StudyGroup).WithMany(p => p.LtRoomBookings)
//                .HasForeignKey(d => d.StudyGroupId)
//                .HasConstraintName("FK__LT_Room_B__study__0D44F85C");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.LtRoomBookings)
//                .HasForeignKey(d => d.TutorId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__LT_Room_B__tutor__0B5CAFEA");
//        });

//        modelBuilder.Entity<LtRoomSchedule>(entity =>
//        {
//            entity.HasKey(e => e.LtScheduleId).HasName("PK__LT_Room___6866EEFA2BF64480");

//            entity.ToTable("LT_Room_Schedule");

//            entity.Property(e => e.LtScheduleId).HasColumnName("lt_schedule_id");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.Day)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("day");
//            entity.Property(e => e.EndDate).HasColumnName("end_date");
//            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
//            entity.Property(e => e.StartDate).HasColumnName("start_date");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Available")
//                .HasColumnName("status");
//            entity.Property(e => e.Time)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("time");

//            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomSchedules)
//                .HasForeignKey(d => d.LtRoomId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__LT_Room_S__lt_ro__6BE40491");
//        });

//        //modelBuilder.Entity<Payment>(entity =>
//        //{
//        //    entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

//        //    entity.ToTable("Payment");

//        //    entity.Property(e => e.PaymentId).HasColumnName("payment_id");
//        //    entity.Property(e => e.Amount)
//        //        .HasColumnType("decimal(10, 2)")
//        //        .HasColumnName("amount");
//        //    entity.Property(e => e.FeeId).HasColumnName("fee_id");
//        //    entity.Property(e => e.ParentStatus)
//        //        .HasMaxLength(20)
//        //        .IsUnicode(false)
//        //        .HasColumnName("parent_status");
//        //    entity.Property(e => e.PaymentDate)
//        //        .HasDefaultValueSql("(getdate())")
//        //        .HasColumnType("datetime")
//        //        .HasColumnName("payment_date");
//        //    entity.Property(e => e.PaymentType)
//        //        .HasMaxLength(20)
//        //        .IsUnicode(false)
//        //        .HasColumnName("payment_type");
//        //    entity.Property(e => e.Remarks)
//        //        .HasMaxLength(200)
//        //        .IsUnicode(false)
//        //        .HasColumnName("remarks");
//        //    entity.Property(e => e.TutorStatus)
//        //        .HasMaxLength(20)
//        //        .IsUnicode(false)
//        //        .HasColumnName("tutor_status");

//        //    entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
//        //        .HasForeignKey(d => d.FeeId)
//        //        .HasConstraintName("FK__Payment__fee_id__2645B050");
//        //});
//        modelBuilder.Entity<TutorPaymentAccount>(entity =>
//        {
//            entity.ToTable("Tutor_Payment_Account");

//            entity.HasKey(e => e.AccountId);

//            entity.Property(e => e.AccountId).HasColumnName("account_id");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//            entity.Property(e => e.BankName)
//                .HasMaxLength(100).IsUnicode(false)
//                .HasColumnName("bank_name");

//            entity.Property(e => e.AccountHolderName)
//                .HasMaxLength(150).IsUnicode(false)
//                .HasColumnName("account_holder_name");

//            entity.Property(e => e.AccountNumber)
//                .HasMaxLength(50).IsUnicode(false)
//                .HasColumnName("account_number");

//            entity.Property(e => e.AccountType)
//                .HasMaxLength(20).IsUnicode(false)
//                .HasColumnName("account_type");

//            entity.Property(e => e.IsActive).HasColumnName("is_active");
//            entity.Property(e => e.CreatedAt).HasColumnName("created_at");
//            entity.Property(e => e.UpdatedAt).HasColumnName("updated_at");

//            entity.HasOne(e => e.Tutor)
//                .WithMany()
//                .HasForeignKey(e => e.TutorId)
//                .OnDelete(DeleteBehavior.Restrict);
//        });

//        modelBuilder.Entity<ParentStudent>(entity =>
//        {
//            entity.ToTable("Parent_Student");

//            entity.HasKey(e => e.ParentStudentId);

//            entity.Property(e => e.ParentStudentId)
//                .HasColumnName("parent_student_id");

//            entity.Property(e => e.ParentUserId)
//                .HasColumnName("parent_user_id");

//            entity.Property(e => e.StudentId)
//                .HasColumnName("student_id");

//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("status");

//            entity.Property(e => e.CreatedAt)
//                .HasColumnName("created_at");

//            entity.HasIndex(e => new { e.ParentUserId, e.StudentId })
//                .IsUnique();
//        });

//        modelBuilder.Entity<Payment>(entity =>
//        {
//            entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

//            entity.ToTable("Payment");

//            entity.Property(e => e.PaymentId).HasColumnName("payment_id");
//            entity.Property(e => e.Amount)
//                .HasColumnType("decimal(10, 2)")
//                .HasColumnName("amount");
//            entity.Property(e => e.FeeId).HasColumnName("fee_id");
//            entity.Property(e => e.ParentStatus)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("parent_status");
//            entity.Property(e => e.PaymentDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("payment_date");
//            entity.Property(e => e.PaymentType)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("payment_type");
//            entity.Property(e => e.Remarks)
//                .HasMaxLength(200)
//                .IsUnicode(false)
//                .HasColumnName("remarks");
//            entity.Property(e => e.TutorStatus)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("tutor_status");

//            entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
//                .HasForeignKey(d => d.FeeId)
//                .HasConstraintName("FK__Payment__fee_id__2645B050");
//            entity.Property(e => e.SubmittedByUserId)
//        .HasColumnName("submitted_by_user_id");

//            entity.Property(e => e.TransactionReference)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("transaction_reference");

//            entity.Property(e => e.PaymentProofPath)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("payment_proof_path");

//            entity.Property(e => e.PaymentStatus)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("payment_status")
//                .HasDefaultValue("Pending");

//            entity.Property(e => e.RejectionReason)
//                .HasMaxLength(500)
//                .HasColumnName("rejection_reason");

//            entity.Property(e => e.ReviewedAt)
//                .HasColumnName("reviewed_at")
//                .HasColumnType("datetime2(0)");

//            entity.Property(e => e.ReviewedByTutorId)
//                .HasColumnName("reviewed_by_tutor_id");

//            entity.Property(e => e.AccountId)
//                .HasColumnName("account_id");

//            entity.Property(e => e.PaidToBankName)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("paid_to_bank_name");

//            entity.Property(e => e.PaidToAccountHolder)
//                .HasMaxLength(150)
//                .IsUnicode(false)
//                .HasColumnName("paid_to_account_holder");

//            entity.Property(e => e.PaidToAccountNumber)
//                .HasMaxLength(50)
//                .IsUnicode(false)
//                .HasColumnName("paid_to_account_number");

//            entity.HasOne<TutorPaymentAccount>()
//                .WithMany()
//                .HasForeignKey(e => e.AccountId)
//                .OnDelete(DeleteBehavior.Restrict);

//            entity.HasOne<User>()
//                .WithMany()
//                .HasForeignKey(e => e.SubmittedByUserId)
//                .OnDelete(DeleteBehavior.Restrict);

//            entity.HasOne<Tutor>()
//                .WithMany()
//                .HasForeignKey(e => e.ReviewedByTutorId)
//                .OnDelete(DeleteBehavior.Restrict);

//        });

//        modelBuilder.Entity<ProgrammingLanguage>(entity =>
//        {
//            entity.HasKey(e => e.LanguageId).HasName("PK__Programm__804CF6B324CAF069");

//            entity.ToTable("Programming_Language");

//            entity.HasIndex(e => e.LanguageName, "UQ__Programm__9CE823832DBD0393").IsUnique();

//            entity.Property(e => e.LanguageId).HasColumnName("language_id");
//            entity.Property(e => e.LanguageName)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("language_name");
//            entity.Property(e => e.Status)
//                .HasDefaultValue(true)
//                .HasColumnName("status");
//        });

//        modelBuilder.Entity<Request>(entity =>
//        {
//            entity.HasKey(e => e.RequestId).HasName("PK__Request__18D3B90F519F4A7A");

//            entity.ToTable("Request");

//            entity.Property(e => e.RequestId).HasColumnName("request_id");
//            entity.Property(e => e.ClassDate).HasColumnName("class_date");
//            entity.Property(e => e.OriginalClassDate).HasColumnName("original_class_date");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.Day)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("day");
//            entity.Property(e => e.LearningDuration).HasColumnName("learning_duration");
//            entity.Property(e => e.LearningDurationUnit)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("learning_duration_unit");
//            entity.Property(e => e.LearningMode)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("learning_mode");
//            entity.Property(e => e.ParentRequestId).HasColumnName("parent_request_id");
//            entity.Property(e => e.RequestDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("request_date");
//            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
//            entity.Property(e => e.RequestType)
//                .HasMaxLength(50)
//                .IsUnicode(false)
//                .HasColumnName("request_type");
//            entity.Property(e => e.ResponseDeadline)
//                .HasColumnType("datetime")
//                .HasColumnName("response_deadline");
//            entity.Property(e => e.Status)
//                .HasMaxLength(50)
//                .IsUnicode(false);
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
//            entity.Property(e => e.Time)
//                .HasMaxLength(100)
//                .IsUnicode(false);
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//            entity.Property(e => e.TutorSequence).HasColumnName("tutor_sequence");

//            entity.HasOne(d => d.Course).WithMany(p => p.Requests)
//                .HasForeignKey(d => d.CourseId)
//                .HasConstraintName("FK__Request__course___5FB337D6");

//            entity.HasOne(d => d.RequestGroup).WithMany(p => p.Requests)
//                .HasForeignKey(d => d.RequestGroupId)
//                .HasConstraintName("FK_Request_RequestGroup");

//            entity.HasOne(d => d.Student).WithMany(p => p.Requests)
//                .HasForeignKey(d => d.StudentId)
//                .HasConstraintName("FK__Request__student__5DCAEF64");

//            entity.HasOne(d => d.StudyGroup).WithMany(p => p.Requests)
//                .HasForeignKey(d => d.StudyGroupId)
//                .HasConstraintName("FK_Request_Study_Group");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.Requests)
//                .HasForeignKey(d => d.TutorId)
//                .HasConstraintName("FK__Request__tutor_i__5EBF139D");
//        });

//        modelBuilder.Entity<RequestCoursePlan>(entity =>
//        {
//            entity.HasKey(e => e.PlanId).HasName("PK__Request___BE9F8F1D949AF30C");

//            entity.ToTable("Request_Course_Plan");

//            entity.HasIndex(e => e.RequestGroupId, "UQ__Request___30D47C28D307C790").IsUnique();

//            entity.Property(e => e.PlanId).HasColumnName("plan_id");
//            entity.Property(e => e.ApprovedByTutorId).HasColumnName("approved_by_tutor_id");
//            entity.Property(e => e.ApprovedDate)
//                .HasColumnType("datetime")
//                .HasColumnName("approved_date");
//            entity.Property(e => e.ClassDurationMinutes).HasColumnName("class_duration_minutes");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.OriginalClassesPerWeek).HasColumnName("original_classes_per_week");
//            entity.Property(e => e.OriginalDurationWeeks).HasColumnName("original_duration_weeks");
//            entity.Property(e => e.PlanType)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("plan_type");
//            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
//            entity.Property(e => e.RequestedClassesPerWeek).HasColumnName("requested_classes_per_week");
//            entity.Property(e => e.RequestedDurationWeeks).HasColumnName("requested_duration_weeks");
//            entity.Property(e => e.StartDate).HasColumnName("start_date");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Pending")
//                .HasColumnName("status");
//            entity.Property(e => e.TargetEndDate).HasColumnName("target_end_date");
//            entity.Property(e => e.TotalClasses).HasColumnName("total_classes");
//            entity.Property(e => e.TutorRemarks)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("tutor_remarks");

//            entity.HasOne(d => d.ApprovedByTutor).WithMany(p => p.RequestCoursePlans)
//                .HasForeignKey(d => d.ApprovedByTutorId)
//                .HasConstraintName("FK_RequestCoursePlan_Tutor");

//            entity.HasOne(d => d.RequestGroup).WithOne(p => p.RequestCoursePlan)
//                .HasForeignKey<RequestCoursePlan>(d => d.RequestGroupId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Request_C__reque__43A1090D");
//        });

//        modelBuilder.Entity<RequestGroup>(entity =>
//        {
//            entity.HasKey(e => e.RequestGroupId).HasName("PK__Request___30D47C2981974292");

//            entity.ToTable("Request_Group");

//            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.CurrentRequestId).HasColumnName("current_request_id");
//            entity.Property(e => e.Status)
//                .HasMaxLength(30)
//                .IsUnicode(false)
//                .HasColumnName("status");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");

//            entity.HasOne(d => d.Course).WithMany(p => p.RequestGroups)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Request_G__cours__51300E55");

//            entity.HasOne(d => d.Student).WithMany(p => p.RequestGroups)
//                .HasForeignKey(d => d.StudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Request_G__stude__503BEA1C");
//        });

//        modelBuilder.Entity<Schedule>(entity =>
//        {
//            entity.HasKey(e => e.ScheduleId).HasName("PK__Schedule__C46A8A6FEF990444");

//            entity.ToTable("Schedule");

//            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
//            entity.Property(e => e.Day)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("day");
//            entity.Property(e => e.EndDate).HasColumnName("end_date");
//            entity.Property(e => e.StartDate).HasColumnName("start_date");
//            entity.Property(e => e.Time)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("time");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//            entity.Property(e => e.Type)
//                .HasMaxLength(50)
//                .IsUnicode(false);

//            entity.HasOne(d => d.Tutor).WithMany(p => p.Schedules)
//                .HasForeignKey(d => d.TutorId)
//                .HasConstraintName("FK__Schedule__tutor___5629CD9C");
//        });

//        modelBuilder.Entity<Student>(entity =>
//        {
//            entity.HasKey(e => e.StudentId).HasName("PK__Student__2A33069A6C1D77D6");

//            entity.ToTable("Student");

//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.FatherCnic)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("Father_Cnic");
//            entity.Property(e => e.FeeResponsibility)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("fee_responsibility");
//            entity.Property(e => e.Location)
//                .IsUnicode(false)
//                .HasColumnName("location");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("status");
//            entity.Property(e => e.UserId).HasColumnName("user_id");

//            entity.HasOne(d => d.User).WithMany(p => p.Students)
//                .HasForeignKey(d => d.UserId)
//                .HasConstraintName("FK__Student__user_id__5165187F");
//        });

//        modelBuilder.Entity<StudentCourse>(entity =>
//        {
//            entity.HasKey(e => new { e.StudentId, e.CourseId })
//                .HasName("PK__Student___D2C2E9E09DC4D622");

//            entity.ToTable("Student_Course");

//            entity.Property(e => e.StudentId)
//                .HasColumnName("student_id");

//            entity.Property(e => e.CourseId)
//                .HasColumnName("course_id");

//            entity.Property(e => e.Grade)
//                .HasMaxLength(10)
//                .IsUnicode(false)
//                .HasColumnName("grade");

//            entity.Property(e => e.PreferredLanguageId)
//                .HasColumnName("preferred_language_id");

//            // =========================================
//            // STUDENT COURSE ENROLLMENT PLAN COLUMNS
//            // =========================================

//            entity.Property(e => e.SelectedPlanType)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("selected_plan_type");

//            entity.Property(e => e.SelectedDurationWeeks)
//                .HasColumnName("selected_duration_weeks");

//            entity.Property(e => e.SelectedClassesPerWeek)
//                .HasColumnName("selected_classes_per_week");

//            entity.Property(e => e.SelectedTotalClasses)
//                .HasColumnName("selected_total_classes");

//            // =========================================
//            // RELATIONSHIPS
//            // =========================================

//            entity.HasOne(d => d.Course)
//                .WithMany(p => p.StudentCourses)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Student_C__cours__72C60C4A");

//            entity.HasOne(d => d.PreferredLanguage)
//                .WithMany(p => p.StudentCourses)
//                .HasForeignKey(d => d.PreferredLanguageId)
//                .HasConstraintName("FK_StudentCourse_Language");
//        });

//        modelBuilder.Entity<StudentCourseContent>(entity =>
//        {
//            entity.HasKey(e => e.ContentId).HasName("PK__Student___655FE5105D0E97CF");

//            entity.ToTable("Student_Course_Content");

//            entity.Property(e => e.ContentId).HasColumnName("content_id");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.Description)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("description");
//            entity.Property(e => e.FileName)
//                .HasMaxLength(255)
//                .IsUnicode(false)
//                .HasColumnName("file_name");
//            entity.Property(e => e.FilePath)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("file_path");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.Title)
//                .HasMaxLength(150)
//                .IsUnicode(false)
//                .HasColumnName("title");
//            entity.Property(e => e.UploadedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("uploaded_date");

//            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseContents)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Student_C__cours__56E8E7AB");

//            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseContents)
//                .HasForeignKey(d => d.StudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Student_C__stude__55F4C372");
//        });

//        modelBuilder.Entity<StudentCourseFee>(entity =>
//        {
//            entity.HasKey(e => e.FeeId).HasName("PK__Student___A19C8AFB7090B923");

//            entity.ToTable("Student_Course_Fee");

//            entity.HasIndex(e => new { e.StudentId, e.TutorId, e.CourseId }, "UQ__Student___80B1FDBC799B4612").IsUnique();

//            entity.Property(e => e.FeeId).HasColumnName("fee_id");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.FeeResponsibility)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Parent")
//                .HasColumnName("fee_responsibility");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.TotalFee)
//                .HasColumnType("decimal(10, 2)")
//                .HasColumnName("total_fee");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseFees)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Student_C__cours__22751F6C");

//            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseFees)
//                .HasForeignKey(d => d.StudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Student_C__stude__208CD6FA");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.StudentCourseFees)
//                .HasForeignKey(d => d.TutorId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Student_C__tutor__2180FB33");
//        });

//        modelBuilder.Entity<StudentFriend>(entity =>
//        {
//            entity.HasKey(e => e.FriendshipId).HasName("PK__Student___BC802BCFF5EB167E");

//            entity.ToTable("Student_Friend");

//            entity.Property(e => e.FriendshipId).HasColumnName("friendship_id");
//            entity.Property(e => e.AcceptedDate)
//                .HasColumnType("datetime")
//                .HasColumnName("accepted_date");
//            entity.Property(e => e.FriendStudentId).HasColumnName("friend_student_id");
//            entity.Property(e => e.RequestedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("requested_date");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Pending")
//                .HasColumnName("status");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");

//            entity.HasOne(d => d.FriendStudent).WithMany(p => p.StudentFriendFriendStudents)
//                .HasForeignKey(d => d.FriendStudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Student_F__frien__72910220");

//            entity.HasOne(d => d.Student).WithMany(p => p.StudentFriendStudents)
//                .HasForeignKey(d => d.StudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Student_F__stude__719CDDE7");
//        });

//        modelBuilder.Entity<StudentSchedule>(entity =>
//        {
//            entity.HasKey(e => e.ScheduleId).HasName("PK__Student___C46A8A6FA77E8ECE");

//            entity.ToTable("Student_Schedule");

//            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
//            entity.Property(e => e.Day)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("day");
//            entity.Property(e => e.EndDate).HasColumnName("end_date");
//            entity.Property(e => e.StartDate).HasColumnName("start_date");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.Time)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("time");
//            entity.Property(e => e.Type)
//                .HasMaxLength(50)
//                .IsUnicode(false);

//            entity.HasOne(d => d.Student).WithMany(p => p.StudentSchedules)
//                .HasForeignKey(d => d.StudentId)
//                .HasConstraintName("FK__Student_S__stude__6D0D32F4");
//        });

//        modelBuilder.Entity<StudyGroup>(entity =>
//        {
//            entity.HasKey(e => e.StudyGroupId).HasName("PK__Study_Gr__2471BA04515DEE7C");

//            entity.ToTable("Study_Group");

//            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.CreatedByStudentId).HasColumnName("created_by_student_id");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.GroupName)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("group_name");
//            entity.Property(e => e.MaxStudents)
//                .HasDefaultValue(10)
//                .HasColumnName("max_students");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Open")
//                .HasColumnName("status");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//            entity.HasOne(d => d.Course).WithMany(p => p.StudyGroups)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Study_Gro__cours__7B264821");

//            entity.HasOne(d => d.CreatedByStudent).WithMany(p => p.StudyGroups)
//                .HasForeignKey(d => d.CreatedByStudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Study_Gro__creat__7A3223E8");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.StudyGroups)
//                .HasForeignKey(d => d.TutorId)
//                .HasConstraintName("FK__Study_Gro__tutor__7C1A6C5A");
//        });

//        modelBuilder.Entity<StudyGroupInvitation>(entity =>
//        {
//            entity.HasKey(e => e.InvitationId).HasName("PK__Study_Gr__94B74D7CA40D19B2");

//            entity.ToTable("Study_Group_Invitation");

//            entity.Property(e => e.InvitationId).HasColumnName("invitation_id");
//            entity.Property(e => e.InvitationDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("invitation_date");
//            entity.Property(e => e.InvitedByStudentId).HasColumnName("invited_by_student_id");
//            entity.Property(e => e.InvitedStudentId).HasColumnName("invited_student_id");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Pending")
//                .HasColumnName("status");
//            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

//            entity.HasOne(d => d.InvitedByStudent).WithMany(p => p.StudyGroupInvitationInvitedByStudents)
//                .HasForeignKey(d => d.InvitedByStudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Study_Gro__invit__2057CCD0");

//            entity.HasOne(d => d.InvitedStudent).WithMany(p => p.StudyGroupInvitationInvitedStudents)
//                .HasForeignKey(d => d.InvitedStudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Study_Gro__invit__1F63A897");

//            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupInvitations)
//                .HasForeignKey(d => d.StudyGroupId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Study_Gro__study__1E6F845E");
//        });

//        modelBuilder.Entity<StudyGroupMember>(entity =>
//        {
//            entity.HasKey(e => e.GroupMemberId).HasName("PK__Study_Gr__F3C66B8C02A9B3E4");

//            entity.ToTable("Study_Group_Member");

//            entity.HasIndex(e => new { e.StudyGroupId, e.StudentId }, "UQ__Study_Gr__96D28A6CDBC8BD28").IsUnique();

//            entity.Property(e => e.GroupMemberId).HasColumnName("group_member_id");
//            entity.Property(e => e.JoinedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("joined_date");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Active")
//                .HasColumnName("status");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

//            entity.HasOne(d => d.Student).WithMany(p => p.StudyGroupMembers)
//                .HasForeignKey(d => d.StudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Study_Gro__stude__04AFB25B");

//            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupMembers)
//                .HasForeignKey(d => d.StudyGroupId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Study_Gro__study__03BB8E22");
//        });

//        modelBuilder.Entity<Tutor>(entity =>
//        {
//            entity.HasKey(e => e.TutorId).HasName("PK__Tutor__50DE5D0142BF8F72");

//            entity.ToTable("Tutor");

//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//            entity.Property(e => e.Experience).HasColumnName("experience");
//            entity.Property(e => e.Location)
//                .IsUnicode(false)
//                .HasColumnName("location");
//            entity.Property(e => e.Qualification)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("qualification");
//            entity.Property(e => e.Radius).HasColumnName("radius");
//            entity.Property(e => e.Status)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("status");
//            entity.Property(e => e.TeachingMode)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("teaching_mode");
//            entity.Property(e => e.UserId).HasColumnName("user_id");

//            entity.HasOne(d => d.User).WithMany(p => p.Tutors)
//                .HasForeignKey(d => d.UserId)
//                .HasConstraintName("FK__Tutor__user_id__4E88ABD4");
//        });

//        modelBuilder.Entity<TutorCourse>(entity =>
//        {
//            entity.HasKey(e => new { e.TutorId, e.CourseId }).HasName("PK__Tutor_Co__A82FB27BA4857372");

//            entity.ToTable("Tutor_Course");

//            entity.HasIndex(e => e.GradeVerificationStatus, "IX_TutorCourse_Verification");

//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.CompletedDate)
//                .HasColumnType("datetime")
//                .HasColumnName("completed_date");
//            entity.Property(e => e.Grade)
//                .HasMaxLength(10)
//                .IsUnicode(false)
//                .HasColumnName("grade");
//            entity.Property(e => e.GradeVerificationStatus)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Pending")
//                .HasColumnName("grade_verification_status");
//            entity.Property(e => e.Institute)
//                .HasMaxLength(150)
//                .IsUnicode(false)
//                .HasColumnName("institute");
//            entity.Property(e => e.IsCompleted).HasColumnName("is_completed");
//            entity.Property(e => e.LabCompleted).HasColumnName("lab_completed");
//            entity.Property(e => e.VerificationRemarks)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("verification_remarks");
//            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
//            entity.Property(e => e.VerifiedDate)
//                .HasColumnType("datetime")
//                .HasColumnName("verified_date");

//            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourses)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Tutor_Cou__cours__59FA5E80");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourses)
//                .HasForeignKey(d => d.TutorId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Tutor_Cou__tutor__59063A47");

//            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourses)
//                .HasForeignKey(d => d.VerifiedBy)
//                .HasConstraintName("FK_TutorCourse_VerifiedBy");
//        });

//        modelBuilder.Entity<TutorCourseEvidence>(entity =>
//        {
//            entity.HasKey(e => e.EvidenceId).HasName("PK__Tutor_Co__C59A788E1101AD43");

//            entity.ToTable("Tutor_Course_Evidence");

//            entity.HasIndex(e => e.VerificationStatus, "IX_CourseEvidence_Status");

//            entity.Property(e => e.EvidenceId).HasColumnName("evidence_id");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.EvidenceType)
//                .HasMaxLength(30)
//                .IsUnicode(false)
//                .HasColumnName("evidence_type");
//            entity.Property(e => e.FileName)
//                .HasMaxLength(255)
//                .IsUnicode(false)
//                .HasColumnName("file_name");
//            entity.Property(e => e.FilePath)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("file_path");
//            entity.Property(e => e.Remarks)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("remarks");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//            entity.Property(e => e.UploadedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("uploaded_date");
//            entity.Property(e => e.VerificationStatus)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Pending")
//                .HasColumnName("verification_status");
//            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
//            entity.Property(e => e.VerifiedDate)
//                .HasColumnType("datetime")
//                .HasColumnName("verified_date");

//            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourseEvidences)
//                .HasForeignKey(d => d.VerifiedBy)
//                .HasConstraintName("FK__Tutor_Cou__verif__2F9A1060");

//            entity.HasOne(d => d.TutorCourse).WithMany(p => p.TutorCourseEvidences)
//                .HasForeignKey(d => new { d.TutorId, d.CourseId })
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Tutor_Course_Evi__2EA5EC27");
//        });

//        modelBuilder.Entity<TutorCourseRate>(entity =>
//        {
//            entity.HasKey(e => e.RateId).HasName("PK__Tutor_Co__75920B42B74529C1");

//            entity.ToTable("Tutor_Course_Rate");

//            entity.Property(e => e.RateId).HasColumnName("rate_id");
//            entity.Property(e => e.AdminSetMaxHourlyRate)
//                .HasColumnType("decimal(10, 2)")
//                .HasColumnName("admin_set_max_hourly_rate");
//            entity.Property(e => e.AdminSetMinHourlyRate)
//                .HasColumnType("decimal(10, 2)")
//                .HasColumnName("admin_set_min_hourly_rate");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.HourlyRate)
//                .HasColumnType("decimal(10, 2)")
//                .HasColumnName("hourly_rate");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourseRates)
//                .HasForeignKey(d => d.CourseId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Tutor_Cou__cours__1BC821DD");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourseRates)
//                .HasForeignKey(d => d.TutorId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Tutor_Cou__tutor__1AD3FDA4");
//        });

//        modelBuilder.Entity<TutorPreviousTeacher>(entity =>
//        {
//            entity.HasKey(e => e.PreviousTeacherId).HasName("PK__Tutor_Pr__E6BA194949C9F9DB");

//            entity.ToTable("Tutor_Previous_Teacher");

//            entity.HasIndex(e => e.TeacherName, "IX_PreviousTeacher_Name");

//            entity.Property(e => e.PreviousTeacherId).HasColumnName("previous_teacher_id");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");
//            entity.Property(e => e.Description)
//                .HasMaxLength(500)
//                .IsUnicode(false)
//                .HasColumnName("description");
//            entity.Property(e => e.Institute)
//                .HasMaxLength(150)
//                .IsUnicode(false)
//                .HasColumnName("institute");
//            entity.Property(e => e.StudyYear).HasColumnName("study_year");
//            entity.Property(e => e.TeacherName)
//                .HasMaxLength(150)
//                .IsUnicode(false)
//                .HasColumnName("teacher_name");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//            entity.HasOne(d => d.Course).WithMany(p => p.TutorPreviousTeachers)
//                .HasForeignKey(d => d.CourseId)
//                .HasConstraintName("FK__Tutor_Pre__cours__29E1370A");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorPreviousTeachers)
//                .HasForeignKey(d => d.TutorId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK__Tutor_Pre__tutor__28ED12D1");
//        });

//        modelBuilder.Entity<User>(entity =>
//        {
//            entity.HasKey(e => e.UserId).HasName("PK__Users__B9BE370FAAD384A7");

//            entity.HasIndex(e => e.Email, "UQ__Users__AB6E6164B2DCE846").IsUnique();

//            entity.Property(e => e.UserId).HasColumnName("user_id");
//            entity.Property(e => e.Cnic)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("cnic");
//            entity.Property(e => e.Email)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("email");
//            entity.Property(e => e.FullName)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("full_name");
//            entity.Property(e => e.Password)
//                .HasMaxLength(100)
//                .IsUnicode(false)
//                .HasColumnName("password");
//            entity.Property(e => e.Phone)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("phone");
//            entity.Property(e => e.Role)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("role");

//            entity.Property(e => e.AccountStatus)
//               .HasMaxLength(20)
//               .IsUnicode(false)
//               .HasDefaultValue("Active")
//               .HasColumnName("account_status");

//            entity.Property(e => e.AccountStatusChangedAt)
//                .HasColumnType("datetime2(0)")
//                .HasDefaultValueSql("(sysutcdatetime())")
//                .HasColumnName("account_status_changed_at");
//        });

//        modelBuilder.Entity<RequestSlot>(entity =>
//        {
//            entity.ToTable("Request_Slot");

//            entity.HasKey(e => e.RequestSlotId);

//            entity.Property(e => e.RequestSlotId)
//                .HasColumnName("request_slot_id");

//            entity.Property(e => e.RequestId)
//                .HasColumnName("request_id");

//            entity.Property(e => e.Day)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("day");

//            entity.Property(e => e.StartTime)
//                .HasColumnType("time")
//                .HasColumnName("start_time");

//            entity.Property(e => e.EndTime)
//                .HasColumnType("time")
//                .HasColumnName("end_time");

//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(GETDATE())")
//                .HasColumnName("created_date");

//            entity.HasOne(e => e.Request)
//                .WithMany()
//                .HasForeignKey(e => e.RequestId);
//        });

//        modelBuilder.Entity<TutorCourseProgrammingLanguage>(entity =>
//        {
//            entity.ToTable("Tutor_Course_Programming_Language");

//            // Composite Primary Key
//            entity.HasKey(x => new
//            {
//                x.TutorId,
//                x.CourseId,
//                x.LanguageId
//            });

//            entity.Property(x => x.TutorId)
//                .HasColumnName("tutor_id");

//            entity.Property(x => x.CourseId)
//                .HasColumnName("course_id");

//            entity.Property(x => x.LanguageId)
//                .HasColumnName("language_id");

//            // Relationship with TutorCourse
//            entity.HasOne(x => x.TutorCourse)
//                .WithMany()
//                .HasForeignKey(x => new
//                {
//                    x.TutorId,
//                    x.CourseId
//                });

//            // Relationship with ProgrammingLanguage
//            entity.HasOne(x => x.Language)
//                .WithMany()
//                .HasForeignKey(x => x.LanguageId);
//        });

//        modelBuilder.Entity<CourseLeaveSettlement>(entity =>
//        {
//            entity.ToTable("Course_Leave_Settlement");
//            entity.HasKey(e => e.SettlementId).HasName("PK_Course_Leave_Settlement");

//            entity.HasIndex(e => e.RequestGroupId, "UX_CourseLeave_RequestGroup").IsUnique();

//            entity.Property(e => e.SettlementId)
//                .ValueGeneratedOnAdd()
//                .HasColumnName("settlement_id");
//            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
//            entity.Property(e => e.FeeId).HasColumnName("fee_id");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//            entity.Property(e => e.CourseId).HasColumnName("course_id");
//            entity.Property(e => e.InitiatedByUserId).HasColumnName("initiated_by_user_id");
//            entity.Property(e => e.InitiatedByRole)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasColumnName("initiated_by_role");
//            entity.Property(e => e.CompletedClassCount).HasColumnName("completed_class_count");
//            entity.Property(e => e.CompletedHours)
//                .HasPrecision(10, 2)
//                .HasColumnName("completed_hours");
//            entity.Property(e => e.HourlyRate)
//                .HasPrecision(10, 2)
//                .HasColumnName("hourly_rate");
//            entity.Property(e => e.PayableAmount)
//                .HasPrecision(10, 2)
//                .HasColumnName("payable_amount");
//            entity.Property(e => e.CreatedDate)
//                .HasColumnType("datetime2(0)")
//                .HasColumnName("created_date");

//            entity.HasOne<RequestGroup>()
//                .WithMany()
//                .HasForeignKey(e => e.RequestGroupId)
//                .OnDelete(DeleteBehavior.NoAction)
//                .HasConstraintName("FK_CourseLeave_RequestGroup");
//            entity.HasOne<StudentCourseFee>()
//                .WithMany()
//                .HasForeignKey(e => e.FeeId)
//                .OnDelete(DeleteBehavior.NoAction)
//                .HasConstraintName("FK_CourseLeave_Fee");
//            entity.HasOne<Course>()
//                .WithMany()
//                .HasForeignKey(e => e.CourseId)
//                .OnDelete(DeleteBehavior.NoAction)
//                .HasConstraintName("FK_CourseLeave_Course");
//            entity.HasOne<Student>()
//                .WithMany()
//                .HasForeignKey(e => e.StudentId)
//                .OnDelete(DeleteBehavior.NoAction)
//                .HasConstraintName("FK_CourseLeave_Student");
//            entity.HasOne<Tutor>()
//                .WithMany()
//                .HasForeignKey(e => e.TutorId)
//                .OnDelete(DeleteBehavior.NoAction)
//                .HasConstraintName("FK_CourseLeave_Tutor");
//            entity.HasOne<User>()
//                .WithMany()
//                .HasForeignKey(e => e.InitiatedByUserId)
//                .OnDelete(DeleteBehavior.NoAction)
//                .HasConstraintName("FK_CourseLeave_User");
//        });

//        modelBuilder.Entity<Complaint>(entity =>
//        {
//            entity.ToTable("Complaint", table =>
//            {
//                table.HasCheckConstraint("CK_Complaint_Status", "[status] IN ('Pending','UnderReview','Resolved','Rejected')");
//                table.HasCheckConstraint("CK_Complaint_NoSelfComplaint", "[complainant_user_id] <> [accused_user_id]");
//                table.HasCheckConstraint("CK_Complaint_Reason", "[complaint_reason] IN ('Misbehavior / Misconduct','Unprofessional Behavior','Payment Issues','Attendance Issues','Harassment / Inappropriate Behavior','Violation of Terms and Conditions','Communication Issues','Other')");
//                table.HasCheckConstraint("CK_Complaint_OtherReason", "([complaint_reason] <> 'Other' AND [other_reason] IS NULL) OR ([complaint_reason] = 'Other' AND [other_reason] IS NOT NULL AND LEN(LTRIM(RTRIM([other_reason]))) > 0)");
//            });
//            entity.HasKey(e => e.ComplaintId).HasName("PK_Complaint");
//            entity.HasIndex(e => new { e.ComplainantUserId, e.CreatedAt }, "IX_Complaint_Complainant_CreatedAt");
//            entity.HasIndex(e => new { e.Status, e.CreatedAt }, "IX_Complaint_Status_CreatedAt");
//            entity.HasIndex(e => new { e.AccusedUserId, e.CreatedAt }, "IX_Complaint_Accused_CreatedAt");
//            entity.HasIndex(e => e.RelatedRequestId, "IX_Complaint_RelatedRequestId");
//            entity.HasIndex(e => new { e.ComplainantUserId, e.AccusedUserId, e.RelatedRequestId, e.CreatedAt }, "IX_Complaint_DuplicateCheck");

//            entity.Property(e => e.ComplaintId).ValueGeneratedOnAdd().HasColumnName("complaint_id");
//            entity.Property(e => e.ComplainantUserId).HasColumnName("complainant_user_id");
//            entity.Property(e => e.AccusedUserId).HasColumnName("accused_user_id");
//            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
//            entity.Property(e => e.ComplaintReason).HasMaxLength(80).IsUnicode(false).HasColumnName("complaint_reason");
//            entity.Property(e => e.OtherReason).HasMaxLength(200).HasColumnName("other_reason");
//            entity.Property(e => e.ComplaintDescription).HasMaxLength(4000).HasColumnName("complaint_description");
//            entity.Property(e => e.Status).HasMaxLength(20).IsUnicode(false).HasDefaultValue("Pending").HasColumnName("status");
//            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
//            entity.Property(e => e.ReviewedByUserId).HasColumnName("reviewed_by_user_id");
//            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
//            entity.Property(e => e.UpdatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("updated_at");
//            entity.Property(e => e.ResolvedAt).HasColumnType("datetime2(0)").HasColumnName("resolved_at");

//            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ComplainantUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Complainant");
//            entity.HasOne<User>().WithMany().HasForeignKey(e => e.AccusedUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Accused");
//            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ReviewedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Reviewer");
//            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Request");
//        });

//        modelBuilder.Entity<ComplaintStatusHistory>(entity =>
//        {
//            entity.ToTable("Complaint_Status_History", table =>
//            {
//                table.HasCheckConstraint("CK_ComplaintHistory_NewStatus", "[new_status] IN ('Pending','UnderReview','Resolved','Rejected')");
//                table.HasCheckConstraint("CK_ComplaintHistory_PreviousStatus", "[previous_status] IS NULL OR [previous_status] IN ('Pending','UnderReview','Resolved','Rejected')");
//                table.HasCheckConstraint("CK_ComplaintHistory_ActorRole", "[changed_by_role] IN ('Student','Tutor','Admin')");
//            });
//            entity.HasKey(e => e.ComplaintStatusHistoryId).HasName("PK_Complaint_Status_History");
//            entity.HasIndex(e => new { e.ComplaintId, e.CreatedAt }, "IX_Complaint_Status_History_Complaint_CreatedAt");
//            entity.Property(e => e.ComplaintStatusHistoryId).ValueGeneratedOnAdd().HasColumnName("complaint_status_history_id");
//            entity.Property(e => e.ComplaintId).HasColumnName("complaint_id");
//            entity.Property(e => e.PreviousStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("previous_status");
//            entity.Property(e => e.NewStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("new_status");
//            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
//            entity.Property(e => e.ChangedByUserId).HasColumnName("changed_by_user_id");
//            entity.Property(e => e.ChangedByRole).HasMaxLength(20).IsUnicode(false).HasColumnName("changed_by_role");
//            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
//            entity.HasOne<Complaint>().WithMany().HasForeignKey(e => e.ComplaintId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_Complaint");
//            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ChangedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_User");
//        });

//        modelBuilder.Entity<AccountRestoreRequest>(entity =>
//        {
//            entity.ToTable("Account_Restore_Request");

//            entity.HasKey(e => e.RestoreRequestId)
//                .HasName("PK_Account_Restore_Request");

//            entity.HasIndex(e => e.UserId, "UX_RestoreRequest_OnePendingPerUser")
//                .IsUnique()
//                .HasFilter("[request_status] = 'Pending'");

//            entity.Property(e => e.RestoreRequestId)
//                .HasColumnName("restore_request_id");

//            entity.Property(e => e.UserId)
//                .HasColumnName("user_id");

//            entity.Property(e => e.RequestMessage)
//                .HasMaxLength(1000)
//                .HasColumnName("request_message");

//            entity.Property(e => e.RequestStatus)
//                .HasMaxLength(20)
//                .IsUnicode(false)
//                .HasDefaultValue("Pending")
//                .HasColumnName("request_status");

//            entity.Property(e => e.RequestedAt)
//                .HasColumnType("datetime2(0)")
//                .HasDefaultValueSql("(sysutcdatetime())")
//                .HasColumnName("requested_at");

//            entity.Property(e => e.ReviewedByUserId)
//                .HasColumnName("reviewed_by_user_id");

//            entity.Property(e => e.ReviewedAt)
//                .HasColumnType("datetime2(0)")
//                .HasColumnName("reviewed_at");

//            entity.Property(e => e.AdminRemarks)
//                .HasMaxLength(1000)
//                .HasColumnName("admin_remarks");

//            entity.HasOne(e => e.User)
//                .WithMany(u => u.AccountRestoreRequests)
//                .HasForeignKey(e => e.UserId)
//                .OnDelete(DeleteBehavior.NoAction)
//                .HasConstraintName("FK_RestoreRequest_User");

//            entity.HasOne(e => e.ReviewedByUser)
//                .WithMany(u => u.AccountRestoreRequestsReviewed)
//                .HasForeignKey(e => e.ReviewedByUserId)
//                .OnDelete(DeleteBehavior.NoAction)
//                .HasConstraintName("FK_RestoreRequest_Reviewer");
//        });

//        modelBuilder.Entity<Notification>(entity =>
//        {
//            entity.ToTable("Notification", table =>
//            {
//                table.HasCheckConstraint("CK_Notification_Type", "[notification_type] IN ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder','ClassRescheduled','PaymentRecorded','PaymentConfirmed')");
//                table.HasCheckConstraint("CK_Notification_ReadAt", "([is_read] = 0 AND [read_at] IS NULL) OR ([is_read] = 1 AND [read_at] IS NOT NULL)");
//            });
//            entity.HasKey(e => e.NotificationId).HasName("PK_Notification");
//            entity.HasIndex(e => new { e.UserId, e.DedupeKey }, "UX_Notification_User_Dedupe").IsUnique();
//            entity.HasIndex(e => new { e.UserId, e.IsRead, e.CreatedAt }, "IX_Notification_User_Read_Created");
//            entity.HasIndex(e => e.CreatedAt, "IX_Notification_CreatedAt");
//            entity.Property(e => e.NotificationId).ValueGeneratedOnAdd().HasColumnName("notification_id");
//            entity.Property(e => e.UserId).HasColumnName("user_id");
//            entity.Property(e => e.NotificationType).HasMaxLength(40).IsUnicode(false).HasColumnName("notification_type");
//            entity.Property(e => e.Title).HasMaxLength(160).HasColumnName("title");
//            entity.Property(e => e.Message).HasMaxLength(1000).HasColumnName("message");
//            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
//            entity.Property(e => e.RelatedPaymentId).HasColumnName("related_payment_id");
//            entity.Property(e => e.RelatedClassId).HasColumnName("related_class_id");
//            entity.Property(e => e.IsRead).HasDefaultValue(false).HasColumnName("is_read");
//            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
//            entity.Property(e => e.ReadAt).HasColumnType("datetime2(0)").HasColumnName("read_at");
//            entity.Property(e => e.DedupeKey).HasMaxLength(200).IsUnicode(false).HasColumnName("dedupe_key");
//            entity.Property(e => e.ActionRoute).HasMaxLength(80).IsUnicode(false).HasColumnName("action_route");
//            entity.Property(e => e.ActionId).HasColumnName("action_id");
//            entity.HasOne<User>().WithMany().HasForeignKey(e => e.UserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_User");
//            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Request");
//            entity.HasOne<Payment>().WithMany().HasForeignKey(e => e.RelatedPaymentId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Payment");
//            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedClassId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_ClassRequest");
//        });


//        // ==========================================================
//        // Student_Favourite_Tutor
//        // Created by Migration_Student_Favourite_Tutor.sql.
//        // One row per "student saved this tutor as a favourite".
//        // (student_id, tutor_id) is UNIQUE -> no duplicate favourites.
//        // ==========================================================
//        modelBuilder.Entity<StudentFavouriteTutor>(entity =>
//        {
//            entity.HasKey(e => e.FavouriteId).HasName("PK_Student_Favourite_Tutor");

//            entity.ToTable("Student_Favourite_Tutor");

//            entity.HasIndex(e => new { e.StudentId, e.TutorId }, "UQ_Student_Favourite_Tutor_Student_Tutor").IsUnique();

//            entity.Property(e => e.FavouriteId).HasColumnName("favourite_id");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//            entity.Property(e => e.CreatedDate)
//                .HasDefaultValueSql("(getdate())")
//                .HasColumnType("datetime")
//                .HasColumnName("created_date");

//            entity.HasOne(d => d.Student).WithMany(p => p.StudentFavouriteTutors)
//                .HasForeignKey(d => d.StudentId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK_Student_Favourite_Tutor_Student");

//            entity.HasOne(d => d.Tutor).WithMany(p => p.FavouritedByStudents)
//                .HasForeignKey(d => d.TutorId)
//                .OnDelete(DeleteBehavior.ClientSetNull)
//                .HasConstraintName("FK_Student_Favourite_Tutor_Tutor");
//        });

//        modelBuilder.Entity<ChatMessage>(entity =>
//        {
//            entity.ToTable("ChatMessage", table =>
//            {
//                table.HasCheckConstraint("CK_ChatMessage_NotSelf", "[sender_user_id] <> [receiver_user_id]");
//                table.HasCheckConstraint("CK_ChatMessage_TextNotEmpty", "LEN(LTRIM(RTRIM([message_text]))) > 0");
//                table.HasCheckConstraint("CK_ChatMessage_ReadAt", "([is_read] = 0 AND [read_at] IS NULL) OR ([is_read] = 1 AND [read_at] IS NOT NULL)");
//            });
//            entity.HasKey(e => e.MessageId).HasName("PK_ChatMessage");
//            entity.Property(e => e.MessageId).ValueGeneratedOnAdd().HasColumnName("message_id");
//            entity.Property(e => e.StudentId).HasColumnName("student_id");
//            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//            entity.Property(e => e.SenderUserId).HasColumnName("sender_user_id");
//            entity.Property(e => e.ReceiverUserId).HasColumnName("receiver_user_id");
//            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
//            entity.Property(e => e.MessageText).HasMaxLength(2000).HasColumnName("message_text");
//            entity.Property(e => e.SentAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("sent_at");
//            entity.Property(e => e.IsRead).HasDefaultValue(false).HasColumnName("is_read");
//            entity.Property(e => e.ReadAt).HasColumnType("datetime2(0)").HasColumnName("read_at");
//            entity.HasIndex(e => new { e.StudentId, e.TutorId, e.SentAt, e.MessageId }, "IX_ChatMessage_Conversation");
//            entity.HasIndex(e => new { e.ReceiverUserId, e.IsRead, e.SentAt }, "IX_ChatMessage_Receiver_Unread");
//            entity.HasIndex(e => new { e.SenderUserId, e.SentAt }, "IX_ChatMessage_Sender");
//            entity.HasOne<User>().WithMany().HasForeignKey(e => e.SenderUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Sender");
//            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ReceiverUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Receiver");
//            entity.HasOne<Student>().WithMany().HasForeignKey(e => e.StudentId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Student");
//            entity.HasOne<Tutor>().WithMany().HasForeignKey(e => e.TutorId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Tutor");
//            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Request");
//        });

//        OnModelCreatingPartial(modelBuilder);
//    }

//    partial void OnModelCreatingPartial(ModelBuilder modelBuilder);
//}








































////using System;
////using System.Collections.Generic;
////using Microsoft.EntityFrameworkCore;

////namespace HouseofTutorAPI.Models;

////public partial class HouseofTutorContext : DbContext
////{
////    public HouseofTutorContext()
////    {
////    }

////    public HouseofTutorContext(DbContextOptions<HouseofTutorContext> options)
////        : base(options)
////    {
////    }

////    public virtual DbSet<Course> Courses { get; set; }

////    public virtual DbSet<CourseCode> CourseCodes { get; set; }

////    public virtual DbSet<CoursePlanSession> CoursePlanSessions { get; set; }

////    public virtual DbSet<CourseLeaveSettlement> CourseLeaveSettlements { get; set; }

////    public virtual DbSet<Complaint> Complaints { get; set; }

////    public virtual DbSet<ComplaintStatusHistory> ComplaintStatusHistories { get; set; }

////    public virtual DbSet<Feedback> Feedbacks { get; set; }

////    public virtual DbSet<LtRoom> LtRooms { get; set; }

////    public virtual DbSet<LtRoomBooking> LtRoomBookings { get; set; }

////    public virtual DbSet<LtRoomSchedule> LtRoomSchedules { get; set; }

////    public virtual DbSet<Payment> Payments { get; set; }

////    public virtual DbSet<ProgrammingLanguage> ProgrammingLanguages { get; set; }

////    public virtual DbSet<Request> Requests { get; set; }

////    public virtual DbSet<ClassCancellationRequest> ClassCancellationRequests { get; set; }

////    public virtual DbSet<RequestCoursePlan> RequestCoursePlans { get; set; }

////    public virtual DbSet<RequestGroup> RequestGroups { get; set; }

////    public virtual DbSet<Schedule> Schedules { get; set; }

////    public virtual DbSet<Student> Students { get; set; }

////    public virtual DbSet<StudentCourse> StudentCourses { get; set; }

////    public virtual DbSet<StudentCourseContent> StudentCourseContents { get; set; }

////    public virtual DbSet<StudentCourseFee> StudentCourseFees { get; set; }

////    public virtual DbSet<StudentFriend> StudentFriends { get; set; }

////    public virtual DbSet<StudentSchedule> StudentSchedules { get; set; }

////    public virtual DbSet<StudyGroup> StudyGroups { get; set; }

////    public virtual DbSet<StudyGroupInvitation> StudyGroupInvitations { get; set; }

////    public virtual DbSet<StudyGroupMember> StudyGroupMembers { get; set; }

////    public virtual DbSet<Tutor> Tutors { get; set; }

////    public virtual DbSet<TutorCourse> TutorCourses { get; set; }

////    public virtual DbSet<TutorCourseEvidence> TutorCourseEvidences { get; set; }

////    public virtual DbSet<TutorCourseRate> TutorCourseRates { get; set; }

////    public virtual DbSet<TutorPreviousTeacher> TutorPreviousTeachers { get; set; }

////    public virtual DbSet<TutorCourseProgrammingLanguage> TutorCourseProgrammingLanguages { get; set; }

////    public virtual DbSet<AccountRestoreRequest> AccountRestoreRequests { get; set; } = null!;
////    public DbSet<RequestSlot> RequestSlots { get; set; }

////    public virtual DbSet<ClassReminder> ClassReminders { get; set; } = null!;

////    public virtual DbSet<Notification> Notifications { get; set; }

////    public virtual DbSet<ChatMessage> ChatMessages { get; set; }

////    public virtual DbSet<ParentStudent> ParentStudents { get; set; }

////    public virtual DbSet<TutorPaymentAccount> TutorPaymentAccounts { get; set; }

////    public virtual DbSet<User> Users { get; set; }

////    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder) { }

////    protected override void OnModelCreating(ModelBuilder modelBuilder)
////    {
////        //modelBuilder.Entity<Course>(entity =>
////        //{
////        //    entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AEB9F1622F");

////        //    entity.ToTable("Course");

////        //    entity.Property(e => e.CourseId).HasColumnName("course_id");
////        //    entity.Property(e => e.AdminSetMaxHourlyRate)
////        //        .HasColumnType("decimal(10, 2)")
////        //        .HasColumnName("admin_set_max_hourly_rate");
////        //    entity.Property(e => e.AdminSetMinHourlyRate)
////        //        .HasColumnType("decimal(10, 2)")
////        //        .HasColumnName("admin_set_min_hourly_rate");
////        //    entity.Property(e => e.CourseTitle)
////        //        .HasMaxLength(100)
////        //        .IsUnicode(false)
////        //        .HasColumnName("course_title");
////        //    entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
////        //    entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
////        //    entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
////        //    entity.Property(e => e.TotalStandardClasses)
////        //        .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
////        //        .HasColumnName("total_standard_classes");
////        //});


////        modelBuilder.Entity<Course>(entity =>
////        {
////            entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AE155F5DF4");

////            entity.ToTable("Course");

////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.AdminSetMaxHourlyRate)
////                .HasColumnType("decimal(10, 2)")
////                .HasColumnName("admin_set_max_hourly_rate");
////            entity.Property(e => e.AdminSetMinHourlyRate)
////                .HasColumnType("decimal(10, 2)")
////                .HasColumnName("admin_set_min_hourly_rate");
////            entity.Property(e => e.CourseTitle)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("course_title");
////            entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
////            entity.Property(e => e.IsProgramming).HasColumnName("is_programming");
////            entity.Property(e => e.ProgrammingLanguage)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("programming_language");
////            entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
////            entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
////            entity.Property(e => e.TotalStandardClasses)
////                .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
////                .HasColumnName("total_standard_classes");
////        });

////        modelBuilder.Entity<CourseCode>(entity =>
////        {
////            entity.HasKey(e => e.CourseCodeId).HasName("PK__Course_C__ED853DAC522565D9");

////            entity.ToTable("Course_Code");

////            entity.HasIndex(e => e.CourseCode1, "IX_CourseCode_Code");

////            entity.HasIndex(e => new { e.Institute, e.CourseCode1, e.Program }, "UQ_Course_Code").IsUnique();

////            entity.Property(e => e.CourseCodeId).HasColumnName("course_code_id");
////            entity.Property(e => e.CourseCode1)
////                .HasMaxLength(50)
////                .IsUnicode(false)
////                .HasColumnName("course_code");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.Description)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("description");
////            entity.Property(e => e.Institute)
////                .HasMaxLength(150)
////                .IsUnicode(false)
////                .HasColumnName("institute");
////            entity.Property(e => e.Program)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("program");

////            entity.HasOne(d => d.Course).WithMany(p => p.CourseCodes)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Course_Co__cours__3DE82FB7");
////        });

////        modelBuilder.Entity<CoursePlanSession>(entity =>
////        {
////            entity.HasKey(e => e.SessionId).HasName("PK__Course_P__69B13FDCE707B46D");

////            entity.ToTable("Course_Plan_Session");

////            entity.HasIndex(e => new { e.PlanId, e.ClassNumber }, "UQ__Course_P__35AC26BE9344BB0B").IsUnique();

////            entity.Property(e => e.SessionId).HasColumnName("session_id");
////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
////            entity.Property(e => e.ClassNumber).HasColumnName("class_number");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.EndTime).HasColumnName("end_time");
////            entity.Property(e => e.PlanId).HasColumnName("plan_id");
////            entity.Property(e => e.StartTime).HasColumnName("start_time");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Scheduled")
////                .HasColumnName("status");
////            entity.Property(e => e.WeekNumber).HasColumnName("week_number");

////            entity.HasOne(d => d.Plan).WithMany(p => p.CoursePlanSessions)
////                .HasForeignKey(d => d.PlanId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Course_Pl__plan___51EF2864");
////        });

////        modelBuilder.Entity<Feedback>(entity =>
////        {
////            entity.HasKey(e => e.FeedbackId).HasName("PK__Feedback__7A6B2B8C35A2CDED");

////            entity.ToTable("Feedback");

////            entity.Property(e => e.FeedbackId).HasColumnName("feedback_id");
////            entity.Property(e => e.Comment)
////                .HasMaxLength(255)
////                .IsUnicode(false)
////                .HasColumnName("comment");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.FeedbackBy)
////                .HasMaxLength(20)
////                .HasColumnName("feedback_by");
////            entity.Property(e => e.FeedbackDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("feedback_date");
////            entity.Property(e => e.Rating).HasColumnName("rating");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////            entity.HasOne(d => d.Course).WithMany(p => p.Feedbacks)
////                .HasForeignKey(d => d.CourseId)
////                .HasConstraintName("FK__Feedback__course__66603565");

////            entity.HasOne(d => d.Student).WithMany(p => p.Feedbacks)
////                .HasForeignKey(d => d.StudentId)
////                .HasConstraintName("FK__Feedback__studen__6477ECF3");

////            entity.HasOne(d => d.Tutor).WithMany(p => p.Feedbacks)
////                .HasForeignKey(d => d.TutorId)
////                .HasConstraintName("FK__Feedback__tutor___656C112C");
////        });

////        modelBuilder.Entity<LtRoom>(entity =>
////        {
////            entity.HasKey(e => e.LtRoomId).HasName("PK__LT_Room__C7493DA17983D96F");

////            entity.ToTable("LT_Room");

////            entity.HasIndex(e => e.RoomName, "UQ__LT_Room__1B7D99CD7085811F").IsUnique();

////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
////            entity.Property(e => e.Capacity)
////                .HasDefaultValue(3)
////                .HasColumnName("capacity");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.RoomName)
////                .HasMaxLength(50)
////                .IsUnicode(false)
////                .HasColumnName("room_name");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Active")
////                .HasColumnName("status");
////        });

////        modelBuilder.Entity<LtRoomBooking>(entity =>
////        {
////            entity.HasKey(e => e.LtBookingId).HasName("PK__LT_Room___4ECCAA7FB90BA073");

////            entity.ToTable("LT_Room_Booking");

////            entity.Property(e => e.LtBookingId).HasColumnName("lt_booking_id");
////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.Day)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("day");
////            entity.Property(e => e.EndTime).HasColumnName("end_time");
////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
////            entity.Property(e => e.StartTime).HasColumnName("start_time");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Booked")
////                .HasColumnName("status");
////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////            entity.HasOne(d => d.Course).WithMany(p => p.LtRoomBookings)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__LT_Room_B__cours__0C50D423");

////            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomBookings)
////                .HasForeignKey(d => d.LtRoomId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__LT_Room_B__lt_ro__0A688BB1");

////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.LtRoomBookings)
////                .HasForeignKey(d => d.StudyGroupId)
////                .HasConstraintName("FK__LT_Room_B__study__0D44F85C");

////            entity.HasOne(d => d.Tutor).WithMany(p => p.LtRoomBookings)
////                .HasForeignKey(d => d.TutorId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__LT_Room_B__tutor__0B5CAFEA");
////        });

////        modelBuilder.Entity<LtRoomSchedule>(entity =>
////        {
////            entity.HasKey(e => e.LtScheduleId).HasName("PK__LT_Room___6866EEFA2BF64480");

////            entity.ToTable("LT_Room_Schedule");

////            entity.Property(e => e.LtScheduleId).HasColumnName("lt_schedule_id");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.Day)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("day");
////            entity.Property(e => e.EndDate).HasColumnName("end_date");
////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
////            entity.Property(e => e.StartDate).HasColumnName("start_date");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Available")
////                .HasColumnName("status");
////            entity.Property(e => e.Time)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("time");

////            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomSchedules)
////                .HasForeignKey(d => d.LtRoomId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__LT_Room_S__lt_ro__6BE40491");
////        });

////        //modelBuilder.Entity<Payment>(entity =>
////        //{
////        //    entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

////        //    entity.ToTable("Payment");

////        //    entity.Property(e => e.PaymentId).HasColumnName("payment_id");
////        //    entity.Property(e => e.Amount)
////        //        .HasColumnType("decimal(10, 2)")
////        //        .HasColumnName("amount");
////        //    entity.Property(e => e.FeeId).HasColumnName("fee_id");
////        //    entity.Property(e => e.ParentStatus)
////        //        .HasMaxLength(20)
////        //        .IsUnicode(false)
////        //        .HasColumnName("parent_status");
////        //    entity.Property(e => e.PaymentDate)
////        //        .HasDefaultValueSql("(getdate())")
////        //        .HasColumnType("datetime")
////        //        .HasColumnName("payment_date");
////        //    entity.Property(e => e.PaymentType)
////        //        .HasMaxLength(20)
////        //        .IsUnicode(false)
////        //        .HasColumnName("payment_type");
////        //    entity.Property(e => e.Remarks)
////        //        .HasMaxLength(200)
////        //        .IsUnicode(false)
////        //        .HasColumnName("remarks");
////        //    entity.Property(e => e.TutorStatus)
////        //        .HasMaxLength(20)
////        //        .IsUnicode(false)
////        //        .HasColumnName("tutor_status");

////        //    entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
////        //        .HasForeignKey(d => d.FeeId)
////        //        .HasConstraintName("FK__Payment__fee_id__2645B050");
////        //});
////        modelBuilder.Entity<TutorPaymentAccount>(entity =>
////        {
////            entity.ToTable("Tutor_Payment_Account");

////            entity.HasKey(e => e.AccountId);

////            entity.Property(e => e.AccountId).HasColumnName("account_id");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////            entity.Property(e => e.BankName)
////                .HasMaxLength(100).IsUnicode(false)
////                .HasColumnName("bank_name");

////            entity.Property(e => e.AccountHolderName)
////                .HasMaxLength(150).IsUnicode(false)
////                .HasColumnName("account_holder_name");

////            entity.Property(e => e.AccountNumber)
////                .HasMaxLength(50).IsUnicode(false)
////                .HasColumnName("account_number");

////            entity.Property(e => e.AccountType)
////                .HasMaxLength(20).IsUnicode(false)
////                .HasColumnName("account_type");

////            entity.Property(e => e.IsActive).HasColumnName("is_active");
////            entity.Property(e => e.CreatedAt).HasColumnName("created_at");
////            entity.Property(e => e.UpdatedAt).HasColumnName("updated_at");

////            entity.HasOne(e => e.Tutor)
////                .WithMany()
////                .HasForeignKey(e => e.TutorId)
////                .OnDelete(DeleteBehavior.Restrict);
////        });

////        modelBuilder.Entity<ParentStudent>(entity =>
////        {
////            entity.ToTable("Parent_Student");

////            entity.HasKey(e => e.ParentStudentId);

////            entity.Property(e => e.ParentStudentId)
////                .HasColumnName("parent_student_id");

////            entity.Property(e => e.ParentUserId)
////                .HasColumnName("parent_user_id");

////            entity.Property(e => e.StudentId)
////                .HasColumnName("student_id");

////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("status");

////            entity.Property(e => e.CreatedAt)
////                .HasColumnName("created_at");

////            entity.HasIndex(e => new { e.ParentUserId, e.StudentId })
////                .IsUnique();
////        });

////        modelBuilder.Entity<Payment>(entity =>
////        {
////            entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

////            entity.ToTable("Payment");

////            entity.Property(e => e.PaymentId).HasColumnName("payment_id");
////            entity.Property(e => e.Amount)
////                .HasColumnType("decimal(10, 2)")
////                .HasColumnName("amount");
////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
////            entity.Property(e => e.ParentStatus)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("parent_status");
////            entity.Property(e => e.PaymentDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("payment_date");
////            entity.Property(e => e.PaymentType)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("payment_type");
////            entity.Property(e => e.Remarks)
////                .HasMaxLength(200)
////                .IsUnicode(false)
////                .HasColumnName("remarks");
////            entity.Property(e => e.TutorStatus)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("tutor_status");

////            entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
////                .HasForeignKey(d => d.FeeId)
////                .HasConstraintName("FK__Payment__fee_id__2645B050");
////            entity.Property(e => e.SubmittedByUserId)
////        .HasColumnName("submitted_by_user_id");

////            entity.Property(e => e.TransactionReference)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("transaction_reference");

////            entity.Property(e => e.PaymentProofPath)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("payment_proof_path");

////            entity.Property(e => e.PaymentStatus)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("payment_status")
////                .HasDefaultValue("Pending");

////            entity.Property(e => e.RejectionReason)
////                .HasMaxLength(500)
////                .HasColumnName("rejection_reason");

////            entity.Property(e => e.ReviewedAt)
////                .HasColumnName("reviewed_at")
////                .HasColumnType("datetime2(0)");

////            entity.Property(e => e.ReviewedByTutorId)
////                .HasColumnName("reviewed_by_tutor_id");

////            entity.Property(e => e.AccountId)
////                .HasColumnName("account_id");

////            entity.Property(e => e.PaidToBankName)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("paid_to_bank_name");

////            entity.Property(e => e.PaidToAccountHolder)
////                .HasMaxLength(150)
////                .IsUnicode(false)
////                .HasColumnName("paid_to_account_holder");

////            entity.Property(e => e.PaidToAccountNumber)
////                .HasMaxLength(50)
////                .IsUnicode(false)
////                .HasColumnName("paid_to_account_number");

////            entity.HasOne<TutorPaymentAccount>()
////                .WithMany()
////                .HasForeignKey(e => e.AccountId)
////                .OnDelete(DeleteBehavior.Restrict);

////            entity.HasOne<User>()
////                .WithMany()
////                .HasForeignKey(e => e.SubmittedByUserId)
////                .OnDelete(DeleteBehavior.Restrict);

////            entity.HasOne<Tutor>()
////                .WithMany()
////                .HasForeignKey(e => e.ReviewedByTutorId)
////                .OnDelete(DeleteBehavior.Restrict);

////        });

////        modelBuilder.Entity<ProgrammingLanguage>(entity =>
////        {
////            entity.HasKey(e => e.LanguageId).HasName("PK__Programm__804CF6B324CAF069");

////            entity.ToTable("Programming_Language");

////            entity.HasIndex(e => e.LanguageName, "UQ__Programm__9CE823832DBD0393").IsUnique();

////            entity.Property(e => e.LanguageId).HasColumnName("language_id");
////            entity.Property(e => e.LanguageName)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("language_name");
////            entity.Property(e => e.Status)
////                .HasDefaultValue(true)
////                .HasColumnName("status");
////        });

////        modelBuilder.Entity<Request>(entity =>
////        {
////            entity.HasKey(e => e.RequestId).HasName("PK__Request__18D3B90F519F4A7A");

////            entity.ToTable("Request");

////            entity.Property(e => e.RequestId).HasColumnName("request_id");
////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
////            entity.Property(e => e.OriginalClassDate).HasColumnName("original_class_date");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.Day)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("day");
////            entity.Property(e => e.LearningDuration).HasColumnName("learning_duration");
////            entity.Property(e => e.LearningDurationUnit)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("learning_duration_unit");
////            entity.Property(e => e.LearningMode)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("learning_mode");
////            entity.Property(e => e.ParentRequestId).HasColumnName("parent_request_id");
////            entity.Property(e => e.RequestDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("request_date");
////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
////            entity.Property(e => e.RequestType)
////                .HasMaxLength(50)
////                .IsUnicode(false)
////                .HasColumnName("request_type");
////            entity.Property(e => e.ResponseDeadline)
////                .HasColumnType("datetime")
////                .HasColumnName("response_deadline");
////            entity.Property(e => e.Status)
////                .HasMaxLength(50)
////                .IsUnicode(false);
////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
////            entity.Property(e => e.Time)
////                .HasMaxLength(100)
////                .IsUnicode(false);
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////            entity.Property(e => e.TutorSequence).HasColumnName("tutor_sequence");

////            entity.HasOne(d => d.Course).WithMany(p => p.Requests)
////                .HasForeignKey(d => d.CourseId)
////                .HasConstraintName("FK__Request__course___5FB337D6");

////            entity.HasOne(d => d.RequestGroup).WithMany(p => p.Requests)
////                .HasForeignKey(d => d.RequestGroupId)
////                .HasConstraintName("FK_Request_RequestGroup");

////            entity.HasOne(d => d.Student).WithMany(p => p.Requests)
////                .HasForeignKey(d => d.StudentId)
////                .HasConstraintName("FK__Request__student__5DCAEF64");

////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.Requests)
////                .HasForeignKey(d => d.StudyGroupId)
////                .HasConstraintName("FK_Request_Study_Group");

////            entity.HasOne(d => d.Tutor).WithMany(p => p.Requests)
////                .HasForeignKey(d => d.TutorId)
////                .HasConstraintName("FK__Request__tutor_i__5EBF139D");
////        });

////        modelBuilder.Entity<RequestCoursePlan>(entity =>
////        {
////            entity.HasKey(e => e.PlanId).HasName("PK__Request___BE9F8F1D949AF30C");

////            entity.ToTable("Request_Course_Plan");

////            entity.HasIndex(e => e.RequestGroupId, "UQ__Request___30D47C28D307C790").IsUnique();

////            entity.Property(e => e.PlanId).HasColumnName("plan_id");
////            entity.Property(e => e.ApprovedByTutorId).HasColumnName("approved_by_tutor_id");
////            entity.Property(e => e.ApprovedDate)
////                .HasColumnType("datetime")
////                .HasColumnName("approved_date");
////            entity.Property(e => e.ClassDurationMinutes).HasColumnName("class_duration_minutes");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.OriginalClassesPerWeek).HasColumnName("original_classes_per_week");
////            entity.Property(e => e.OriginalDurationWeeks).HasColumnName("original_duration_weeks");
////            entity.Property(e => e.PlanType)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("plan_type");
////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
////            entity.Property(e => e.RequestedClassesPerWeek).HasColumnName("requested_classes_per_week");
////            entity.Property(e => e.RequestedDurationWeeks).HasColumnName("requested_duration_weeks");
////            entity.Property(e => e.StartDate).HasColumnName("start_date");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Pending")
////                .HasColumnName("status");
////            entity.Property(e => e.TargetEndDate).HasColumnName("target_end_date");
////            entity.Property(e => e.TotalClasses).HasColumnName("total_classes");
////            entity.Property(e => e.TutorRemarks)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("tutor_remarks");

////            entity.HasOne(d => d.ApprovedByTutor).WithMany(p => p.RequestCoursePlans)
////                .HasForeignKey(d => d.ApprovedByTutorId)
////                .HasConstraintName("FK_RequestCoursePlan_Tutor");

////            entity.HasOne(d => d.RequestGroup).WithOne(p => p.RequestCoursePlan)
////                .HasForeignKey<RequestCoursePlan>(d => d.RequestGroupId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Request_C__reque__43A1090D");
////        });

////        modelBuilder.Entity<RequestGroup>(entity =>
////        {
////            entity.HasKey(e => e.RequestGroupId).HasName("PK__Request___30D47C2981974292");

////            entity.ToTable("Request_Group");

////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.CurrentRequestId).HasColumnName("current_request_id");
////            entity.Property(e => e.Status)
////                .HasMaxLength(30)
////                .IsUnicode(false)
////                .HasColumnName("status");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");

////            entity.HasOne(d => d.Course).WithMany(p => p.RequestGroups)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Request_G__cours__51300E55");

////            entity.HasOne(d => d.Student).WithMany(p => p.RequestGroups)
////                .HasForeignKey(d => d.StudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Request_G__stude__503BEA1C");
////        });

////        modelBuilder.Entity<Schedule>(entity =>
////        {
////            entity.HasKey(e => e.ScheduleId).HasName("PK__Schedule__C46A8A6FEF990444");

////            entity.ToTable("Schedule");

////            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
////            entity.Property(e => e.Day)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("day");
////            entity.Property(e => e.EndDate).HasColumnName("end_date");
////            entity.Property(e => e.StartDate).HasColumnName("start_date");
////            entity.Property(e => e.Time)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("time");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////            entity.Property(e => e.Type)
////                .HasMaxLength(50)
////                .IsUnicode(false);

////            entity.HasOne(d => d.Tutor).WithMany(p => p.Schedules)
////                .HasForeignKey(d => d.TutorId)
////                .HasConstraintName("FK__Schedule__tutor___5629CD9C");
////        });

////        modelBuilder.Entity<Student>(entity =>
////        {
////            entity.HasKey(e => e.StudentId).HasName("PK__Student__2A33069A6C1D77D6");

////            entity.ToTable("Student");

////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.FatherCnic)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("Father_Cnic");
////            entity.Property(e => e.FeeResponsibility)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("fee_responsibility");
////            entity.Property(e => e.Location)
////                .IsUnicode(false)
////                .HasColumnName("location");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("status");
////            entity.Property(e => e.UserId).HasColumnName("user_id");

////            entity.HasOne(d => d.User).WithMany(p => p.Students)
////                .HasForeignKey(d => d.UserId)
////                .HasConstraintName("FK__Student__user_id__5165187F");
////        });

////        modelBuilder.Entity<StudentCourse>(entity =>
////        {
////            entity.HasKey(e => new { e.StudentId, e.CourseId })
////                .HasName("PK__Student___D2C2E9E09DC4D622");

////            entity.ToTable("Student_Course");

////            entity.Property(e => e.StudentId)
////                .HasColumnName("student_id");

////            entity.Property(e => e.CourseId)
////                .HasColumnName("course_id");

////            entity.Property(e => e.Grade)
////                .HasMaxLength(10)
////                .IsUnicode(false)
////                .HasColumnName("grade");

////            entity.Property(e => e.PreferredLanguageId)
////                .HasColumnName("preferred_language_id");

////            // =========================================
////            // STUDENT COURSE ENROLLMENT PLAN COLUMNS
////            // =========================================

////            entity.Property(e => e.SelectedPlanType)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("selected_plan_type");

////            entity.Property(e => e.SelectedDurationWeeks)
////                .HasColumnName("selected_duration_weeks");

////            entity.Property(e => e.SelectedClassesPerWeek)
////                .HasColumnName("selected_classes_per_week");

////            entity.Property(e => e.SelectedTotalClasses)
////                .HasColumnName("selected_total_classes");

////            // =========================================
////            // RELATIONSHIPS
////            // =========================================

////            entity.HasOne(d => d.Course)
////                .WithMany(p => p.StudentCourses)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Student_C__cours__72C60C4A");

////            entity.HasOne(d => d.PreferredLanguage)
////                .WithMany(p => p.StudentCourses)
////                .HasForeignKey(d => d.PreferredLanguageId)
////                .HasConstraintName("FK_StudentCourse_Language");
////        });

////        modelBuilder.Entity<StudentCourseContent>(entity =>
////        {
////            entity.HasKey(e => e.ContentId).HasName("PK__Student___655FE5105D0E97CF");

////            entity.ToTable("Student_Course_Content");

////            entity.Property(e => e.ContentId).HasColumnName("content_id");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.Description)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("description");
////            entity.Property(e => e.FileName)
////                .HasMaxLength(255)
////                .IsUnicode(false)
////                .HasColumnName("file_name");
////            entity.Property(e => e.FilePath)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("file_path");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.Title)
////                .HasMaxLength(150)
////                .IsUnicode(false)
////                .HasColumnName("title");
////            entity.Property(e => e.UploadedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("uploaded_date");

////            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseContents)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Student_C__cours__56E8E7AB");

////            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseContents)
////                .HasForeignKey(d => d.StudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Student_C__stude__55F4C372");
////        });

////        modelBuilder.Entity<StudentCourseFee>(entity =>
////        {
////            entity.HasKey(e => e.FeeId).HasName("PK__Student___A19C8AFB7090B923");

////            entity.ToTable("Student_Course_Fee");

////            entity.HasIndex(e => new { e.StudentId, e.TutorId, e.CourseId }, "UQ__Student___80B1FDBC799B4612").IsUnique();

////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.FeeResponsibility)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Parent")
////                .HasColumnName("fee_responsibility");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.TotalFee)
////                .HasColumnType("decimal(10, 2)")
////                .HasColumnName("total_fee");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseFees)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Student_C__cours__22751F6C");

////            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseFees)
////                .HasForeignKey(d => d.StudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Student_C__stude__208CD6FA");

////            entity.HasOne(d => d.Tutor).WithMany(p => p.StudentCourseFees)
////                .HasForeignKey(d => d.TutorId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Student_C__tutor__2180FB33");
////        });

////        modelBuilder.Entity<StudentFriend>(entity =>
////        {
////            entity.HasKey(e => e.FriendshipId).HasName("PK__Student___BC802BCFF5EB167E");

////            entity.ToTable("Student_Friend");

////            entity.Property(e => e.FriendshipId).HasColumnName("friendship_id");
////            entity.Property(e => e.AcceptedDate)
////                .HasColumnType("datetime")
////                .HasColumnName("accepted_date");
////            entity.Property(e => e.FriendStudentId).HasColumnName("friend_student_id");
////            entity.Property(e => e.RequestedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("requested_date");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Pending")
////                .HasColumnName("status");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");

////            entity.HasOne(d => d.FriendStudent).WithMany(p => p.StudentFriendFriendStudents)
////                .HasForeignKey(d => d.FriendStudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Student_F__frien__72910220");

////            entity.HasOne(d => d.Student).WithMany(p => p.StudentFriendStudents)
////                .HasForeignKey(d => d.StudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Student_F__stude__719CDDE7");
////        });

////        modelBuilder.Entity<StudentSchedule>(entity =>
////        {
////            entity.HasKey(e => e.ScheduleId).HasName("PK__Student___C46A8A6FA77E8ECE");

////            entity.ToTable("Student_Schedule");

////            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
////            entity.Property(e => e.Day)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("day");
////            entity.Property(e => e.EndDate).HasColumnName("end_date");
////            entity.Property(e => e.StartDate).HasColumnName("start_date");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.Time)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("time");
////            entity.Property(e => e.Type)
////                .HasMaxLength(50)
////                .IsUnicode(false);

////            entity.HasOne(d => d.Student).WithMany(p => p.StudentSchedules)
////                .HasForeignKey(d => d.StudentId)
////                .HasConstraintName("FK__Student_S__stude__6D0D32F4");
////        });

////        modelBuilder.Entity<StudyGroup>(entity =>
////        {
////            entity.HasKey(e => e.StudyGroupId).HasName("PK__Study_Gr__2471BA04515DEE7C");

////            entity.ToTable("Study_Group");

////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.CreatedByStudentId).HasColumnName("created_by_student_id");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.GroupName)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("group_name");
////            entity.Property(e => e.MaxStudents)
////                .HasDefaultValue(10)
////                .HasColumnName("max_students");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Open")
////                .HasColumnName("status");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////            entity.HasOne(d => d.Course).WithMany(p => p.StudyGroups)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Study_Gro__cours__7B264821");

////            entity.HasOne(d => d.CreatedByStudent).WithMany(p => p.StudyGroups)
////                .HasForeignKey(d => d.CreatedByStudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Study_Gro__creat__7A3223E8");

////            entity.HasOne(d => d.Tutor).WithMany(p => p.StudyGroups)
////                .HasForeignKey(d => d.TutorId)
////                .HasConstraintName("FK__Study_Gro__tutor__7C1A6C5A");
////        });

////        modelBuilder.Entity<StudyGroupInvitation>(entity =>
////        {
////            entity.HasKey(e => e.InvitationId).HasName("PK__Study_Gr__94B74D7CA40D19B2");

////            entity.ToTable("Study_Group_Invitation");

////            entity.Property(e => e.InvitationId).HasColumnName("invitation_id");
////            entity.Property(e => e.InvitationDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("invitation_date");
////            entity.Property(e => e.InvitedByStudentId).HasColumnName("invited_by_student_id");
////            entity.Property(e => e.InvitedStudentId).HasColumnName("invited_student_id");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Pending")
////                .HasColumnName("status");
////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

////            entity.HasOne(d => d.InvitedByStudent).WithMany(p => p.StudyGroupInvitationInvitedByStudents)
////                .HasForeignKey(d => d.InvitedByStudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Study_Gro__invit__2057CCD0");

////            entity.HasOne(d => d.InvitedStudent).WithMany(p => p.StudyGroupInvitationInvitedStudents)
////                .HasForeignKey(d => d.InvitedStudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Study_Gro__invit__1F63A897");

////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupInvitations)
////                .HasForeignKey(d => d.StudyGroupId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Study_Gro__study__1E6F845E");
////        });

////        modelBuilder.Entity<StudyGroupMember>(entity =>
////        {
////            entity.HasKey(e => e.GroupMemberId).HasName("PK__Study_Gr__F3C66B8C02A9B3E4");

////            entity.ToTable("Study_Group_Member");

////            entity.HasIndex(e => new { e.StudyGroupId, e.StudentId }, "UQ__Study_Gr__96D28A6CDBC8BD28").IsUnique();

////            entity.Property(e => e.GroupMemberId).HasColumnName("group_member_id");
////            entity.Property(e => e.JoinedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("joined_date");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Active")
////                .HasColumnName("status");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

////            entity.HasOne(d => d.Student).WithMany(p => p.StudyGroupMembers)
////                .HasForeignKey(d => d.StudentId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Study_Gro__stude__04AFB25B");

////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupMembers)
////                .HasForeignKey(d => d.StudyGroupId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Study_Gro__study__03BB8E22");
////        });

////        modelBuilder.Entity<Tutor>(entity =>
////        {
////            entity.HasKey(e => e.TutorId).HasName("PK__Tutor__50DE5D0142BF8F72");

////            entity.ToTable("Tutor");

////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////            entity.Property(e => e.Experience).HasColumnName("experience");
////            entity.Property(e => e.Location)
////                .IsUnicode(false)
////                .HasColumnName("location");
////            entity.Property(e => e.Qualification)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("qualification");
////            entity.Property(e => e.Radius).HasColumnName("radius");
////            entity.Property(e => e.Status)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("status");
////            entity.Property(e => e.TeachingMode)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("teaching_mode");
////            entity.Property(e => e.UserId).HasColumnName("user_id");

////            entity.HasOne(d => d.User).WithMany(p => p.Tutors)
////                .HasForeignKey(d => d.UserId)
////                .HasConstraintName("FK__Tutor__user_id__4E88ABD4");
////        });

////        modelBuilder.Entity<TutorCourse>(entity =>
////        {
////            entity.HasKey(e => new { e.TutorId, e.CourseId }).HasName("PK__Tutor_Co__A82FB27BA4857372");

////            entity.ToTable("Tutor_Course");

////            entity.HasIndex(e => e.GradeVerificationStatus, "IX_TutorCourse_Verification");

////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.CompletedDate)
////                .HasColumnType("datetime")
////                .HasColumnName("completed_date");
////            entity.Property(e => e.Grade)
////                .HasMaxLength(10)
////                .IsUnicode(false)
////                .HasColumnName("grade");
////            entity.Property(e => e.GradeVerificationStatus)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Pending")
////                .HasColumnName("grade_verification_status");
////            entity.Property(e => e.Institute)
////                .HasMaxLength(150)
////                .IsUnicode(false)
////                .HasColumnName("institute");
////            entity.Property(e => e.IsCompleted).HasColumnName("is_completed");
////            entity.Property(e => e.LabCompleted).HasColumnName("lab_completed");
////            entity.Property(e => e.VerificationRemarks)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("verification_remarks");
////            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
////            entity.Property(e => e.VerifiedDate)
////                .HasColumnType("datetime")
////                .HasColumnName("verified_date");

////            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourses)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Tutor_Cou__cours__59FA5E80");

////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourses)
////                .HasForeignKey(d => d.TutorId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Tutor_Cou__tutor__59063A47");

////            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourses)
////                .HasForeignKey(d => d.VerifiedBy)
////                .HasConstraintName("FK_TutorCourse_VerifiedBy");
////        });

////        modelBuilder.Entity<TutorCourseEvidence>(entity =>
////        {
////            entity.HasKey(e => e.EvidenceId).HasName("PK__Tutor_Co__C59A788E1101AD43");

////            entity.ToTable("Tutor_Course_Evidence");

////            entity.HasIndex(e => e.VerificationStatus, "IX_CourseEvidence_Status");

////            entity.Property(e => e.EvidenceId).HasColumnName("evidence_id");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.EvidenceType)
////                .HasMaxLength(30)
////                .IsUnicode(false)
////                .HasColumnName("evidence_type");
////            entity.Property(e => e.FileName)
////                .HasMaxLength(255)
////                .IsUnicode(false)
////                .HasColumnName("file_name");
////            entity.Property(e => e.FilePath)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("file_path");
////            entity.Property(e => e.Remarks)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("remarks");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////            entity.Property(e => e.UploadedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("uploaded_date");
////            entity.Property(e => e.VerificationStatus)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Pending")
////                .HasColumnName("verification_status");
////            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
////            entity.Property(e => e.VerifiedDate)
////                .HasColumnType("datetime")
////                .HasColumnName("verified_date");

////            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourseEvidences)
////                .HasForeignKey(d => d.VerifiedBy)
////                .HasConstraintName("FK__Tutor_Cou__verif__2F9A1060");

////            entity.HasOne(d => d.TutorCourse).WithMany(p => p.TutorCourseEvidences)
////                .HasForeignKey(d => new { d.TutorId, d.CourseId })
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Tutor_Course_Evi__2EA5EC27");
////        });

////        modelBuilder.Entity<TutorCourseRate>(entity =>
////        {
////            entity.HasKey(e => e.RateId).HasName("PK__Tutor_Co__75920B42B74529C1");

////            entity.ToTable("Tutor_Course_Rate");

////            entity.Property(e => e.RateId).HasColumnName("rate_id");
////            entity.Property(e => e.AdminSetMaxHourlyRate)
////                .HasColumnType("decimal(10, 2)")
////                .HasColumnName("admin_set_max_hourly_rate");
////            entity.Property(e => e.AdminSetMinHourlyRate)
////                .HasColumnType("decimal(10, 2)")
////                .HasColumnName("admin_set_min_hourly_rate");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.HourlyRate)
////                .HasColumnType("decimal(10, 2)")
////                .HasColumnName("hourly_rate");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourseRates)
////                .HasForeignKey(d => d.CourseId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Tutor_Cou__cours__1BC821DD");

////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourseRates)
////                .HasForeignKey(d => d.TutorId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Tutor_Cou__tutor__1AD3FDA4");
////        });

////        modelBuilder.Entity<TutorPreviousTeacher>(entity =>
////        {
////            entity.HasKey(e => e.PreviousTeacherId).HasName("PK__Tutor_Pr__E6BA194949C9F9DB");

////            entity.ToTable("Tutor_Previous_Teacher");

////            entity.HasIndex(e => e.TeacherName, "IX_PreviousTeacher_Name");

////            entity.Property(e => e.PreviousTeacherId).HasColumnName("previous_teacher_id");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(getdate())")
////                .HasColumnType("datetime")
////                .HasColumnName("created_date");
////            entity.Property(e => e.Description)
////                .HasMaxLength(500)
////                .IsUnicode(false)
////                .HasColumnName("description");
////            entity.Property(e => e.Institute)
////                .HasMaxLength(150)
////                .IsUnicode(false)
////                .HasColumnName("institute");
////            entity.Property(e => e.StudyYear).HasColumnName("study_year");
////            entity.Property(e => e.TeacherName)
////                .HasMaxLength(150)
////                .IsUnicode(false)
////                .HasColumnName("teacher_name");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////            entity.HasOne(d => d.Course).WithMany(p => p.TutorPreviousTeachers)
////                .HasForeignKey(d => d.CourseId)
////                .HasConstraintName("FK__Tutor_Pre__cours__29E1370A");

////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorPreviousTeachers)
////                .HasForeignKey(d => d.TutorId)
////                .OnDelete(DeleteBehavior.ClientSetNull)
////                .HasConstraintName("FK__Tutor_Pre__tutor__28ED12D1");
////        });

////        modelBuilder.Entity<User>(entity =>
////        {
////            entity.HasKey(e => e.UserId).HasName("PK__Users__B9BE370FAAD384A7");

////            entity.HasIndex(e => e.Email, "UQ__Users__AB6E6164B2DCE846").IsUnique();

////            entity.Property(e => e.UserId).HasColumnName("user_id");
////            entity.Property(e => e.Cnic)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("cnic");
////            entity.Property(e => e.Email)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("email");
////            entity.Property(e => e.FullName)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("full_name");
////            entity.Property(e => e.Password)
////                .HasMaxLength(100)
////                .IsUnicode(false)
////                .HasColumnName("password");
////            entity.Property(e => e.Phone)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("phone");
////            entity.Property(e => e.Role)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("role");

////            entity.Property(e => e.AccountStatus)
////               .HasMaxLength(20)
////               .IsUnicode(false)
////               .HasDefaultValue("Active")
////               .HasColumnName("account_status");

////            entity.Property(e => e.AccountStatusChangedAt)
////                .HasColumnType("datetime2(0)")
////                .HasDefaultValueSql("(sysutcdatetime())")
////                .HasColumnName("account_status_changed_at");
////        });

////        modelBuilder.Entity<RequestSlot>(entity =>
////        {
////            entity.ToTable("Request_Slot");

////            entity.HasKey(e => e.RequestSlotId);

////            entity.Property(e => e.RequestSlotId)
////                .HasColumnName("request_slot_id");

////            entity.Property(e => e.RequestId)
////                .HasColumnName("request_id");

////            entity.Property(e => e.Day)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("day");

////            entity.Property(e => e.StartTime)
////                .HasColumnType("time")
////                .HasColumnName("start_time");

////            entity.Property(e => e.EndTime)
////                .HasColumnType("time")
////                .HasColumnName("end_time");

////            entity.Property(e => e.CreatedDate)
////                .HasDefaultValueSql("(GETDATE())")
////                .HasColumnName("created_date");

////            entity.HasOne(e => e.Request)
////                .WithMany()
////                .HasForeignKey(e => e.RequestId);
////        });

////        modelBuilder.Entity<TutorCourseProgrammingLanguage>(entity =>
////        {
////            entity.ToTable("Tutor_Course_Programming_Language");

////            // Composite Primary Key
////            entity.HasKey(x => new
////            {
////                x.TutorId,
////                x.CourseId,
////                x.LanguageId
////            });

////            entity.Property(x => x.TutorId)
////                .HasColumnName("tutor_id");

////            entity.Property(x => x.CourseId)
////                .HasColumnName("course_id");

////            entity.Property(x => x.LanguageId)
////                .HasColumnName("language_id");

////            // Relationship with TutorCourse
////            entity.HasOne(x => x.TutorCourse)
////                .WithMany()
////                .HasForeignKey(x => new
////                {
////                    x.TutorId,
////                    x.CourseId
////                });

////            // Relationship with ProgrammingLanguage
////            entity.HasOne(x => x.Language)
////                .WithMany()
////                .HasForeignKey(x => x.LanguageId);
////        });

////        modelBuilder.Entity<CourseLeaveSettlement>(entity =>
////        {
////            entity.ToTable("Course_Leave_Settlement");
////            entity.HasKey(e => e.SettlementId).HasName("PK_Course_Leave_Settlement");

////            entity.HasIndex(e => e.RequestGroupId, "UX_CourseLeave_RequestGroup").IsUnique();

////            entity.Property(e => e.SettlementId)
////                .ValueGeneratedOnAdd()
////                .HasColumnName("settlement_id");
////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////            entity.Property(e => e.InitiatedByUserId).HasColumnName("initiated_by_user_id");
////            entity.Property(e => e.InitiatedByRole)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasColumnName("initiated_by_role");
////            entity.Property(e => e.CompletedClassCount).HasColumnName("completed_class_count");
////            entity.Property(e => e.CompletedHours)
////                .HasPrecision(10, 2)
////                .HasColumnName("completed_hours");
////            entity.Property(e => e.HourlyRate)
////                .HasPrecision(10, 2)
////                .HasColumnName("hourly_rate");
////            entity.Property(e => e.PayableAmount)
////                .HasPrecision(10, 2)
////                .HasColumnName("payable_amount");
////            entity.Property(e => e.CreatedDate)
////                .HasColumnType("datetime2(0)")
////                .HasColumnName("created_date");

////            entity.HasOne<RequestGroup>()
////                .WithMany()
////                .HasForeignKey(e => e.RequestGroupId)
////                .OnDelete(DeleteBehavior.NoAction)
////                .HasConstraintName("FK_CourseLeave_RequestGroup");
////            entity.HasOne<StudentCourseFee>()
////                .WithMany()
////                .HasForeignKey(e => e.FeeId)
////                .OnDelete(DeleteBehavior.NoAction)
////                .HasConstraintName("FK_CourseLeave_Fee");
////            entity.HasOne<Course>()
////                .WithMany()
////                .HasForeignKey(e => e.CourseId)
////                .OnDelete(DeleteBehavior.NoAction)
////                .HasConstraintName("FK_CourseLeave_Course");
////            entity.HasOne<Student>()
////                .WithMany()
////                .HasForeignKey(e => e.StudentId)
////                .OnDelete(DeleteBehavior.NoAction)
////                .HasConstraintName("FK_CourseLeave_Student");
////            entity.HasOne<Tutor>()
////                .WithMany()
////                .HasForeignKey(e => e.TutorId)
////                .OnDelete(DeleteBehavior.NoAction)
////                .HasConstraintName("FK_CourseLeave_Tutor");
////            entity.HasOne<User>()
////                .WithMany()
////                .HasForeignKey(e => e.InitiatedByUserId)
////                .OnDelete(DeleteBehavior.NoAction)
////                .HasConstraintName("FK_CourseLeave_User");
////        });

////        modelBuilder.Entity<Complaint>(entity =>
////        {
////            entity.ToTable("Complaint", table =>
////            {
////                table.HasCheckConstraint("CK_Complaint_Status", "[status] IN ('Pending','UnderReview','Resolved','Rejected')");
////                table.HasCheckConstraint("CK_Complaint_NoSelfComplaint", "[complainant_user_id] <> [accused_user_id]");
////                table.HasCheckConstraint("CK_Complaint_Reason", "[complaint_reason] IN ('Misbehavior / Misconduct','Unprofessional Behavior','Payment Issues','Attendance Issues','Harassment / Inappropriate Behavior','Violation of Terms and Conditions','Communication Issues','Other')");
////                table.HasCheckConstraint("CK_Complaint_OtherReason", "([complaint_reason] <> 'Other' AND [other_reason] IS NULL) OR ([complaint_reason] = 'Other' AND [other_reason] IS NOT NULL AND LEN(LTRIM(RTRIM([other_reason]))) > 0)");
////            });
////            entity.HasKey(e => e.ComplaintId).HasName("PK_Complaint");
////            entity.HasIndex(e => new { e.ComplainantUserId, e.CreatedAt }, "IX_Complaint_Complainant_CreatedAt");
////            entity.HasIndex(e => new { e.Status, e.CreatedAt }, "IX_Complaint_Status_CreatedAt");
////            entity.HasIndex(e => new { e.AccusedUserId, e.CreatedAt }, "IX_Complaint_Accused_CreatedAt");
////            entity.HasIndex(e => e.RelatedRequestId, "IX_Complaint_RelatedRequestId");
////            entity.HasIndex(e => new { e.ComplainantUserId, e.AccusedUserId, e.RelatedRequestId, e.CreatedAt }, "IX_Complaint_DuplicateCheck");

////            entity.Property(e => e.ComplaintId).ValueGeneratedOnAdd().HasColumnName("complaint_id");
////            entity.Property(e => e.ComplainantUserId).HasColumnName("complainant_user_id");
////            entity.Property(e => e.AccusedUserId).HasColumnName("accused_user_id");
////            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
////            entity.Property(e => e.ComplaintReason).HasMaxLength(80).IsUnicode(false).HasColumnName("complaint_reason");
////            entity.Property(e => e.OtherReason).HasMaxLength(200).HasColumnName("other_reason");
////            entity.Property(e => e.ComplaintDescription).HasMaxLength(4000).HasColumnName("complaint_description");
////            entity.Property(e => e.Status).HasMaxLength(20).IsUnicode(false).HasDefaultValue("Pending").HasColumnName("status");
////            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
////            entity.Property(e => e.ReviewedByUserId).HasColumnName("reviewed_by_user_id");
////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
////            entity.Property(e => e.UpdatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("updated_at");
////            entity.Property(e => e.ResolvedAt).HasColumnType("datetime2(0)").HasColumnName("resolved_at");

////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ComplainantUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Complainant");
////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.AccusedUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Accused");
////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ReviewedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Reviewer");
////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Request");
////        });

////        modelBuilder.Entity<ComplaintStatusHistory>(entity =>
////        {
////            entity.ToTable("Complaint_Status_History", table =>
////            {
////                table.HasCheckConstraint("CK_ComplaintHistory_NewStatus", "[new_status] IN ('Pending','UnderReview','Resolved','Rejected')");
////                table.HasCheckConstraint("CK_ComplaintHistory_PreviousStatus", "[previous_status] IS NULL OR [previous_status] IN ('Pending','UnderReview','Resolved','Rejected')");
////                table.HasCheckConstraint("CK_ComplaintHistory_ActorRole", "[changed_by_role] IN ('Student','Tutor','Admin')");
////            });
////            entity.HasKey(e => e.ComplaintStatusHistoryId).HasName("PK_Complaint_Status_History");
////            entity.HasIndex(e => new { e.ComplaintId, e.CreatedAt }, "IX_Complaint_Status_History_Complaint_CreatedAt");
////            entity.Property(e => e.ComplaintStatusHistoryId).ValueGeneratedOnAdd().HasColumnName("complaint_status_history_id");
////            entity.Property(e => e.ComplaintId).HasColumnName("complaint_id");
////            entity.Property(e => e.PreviousStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("previous_status");
////            entity.Property(e => e.NewStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("new_status");
////            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
////            entity.Property(e => e.ChangedByUserId).HasColumnName("changed_by_user_id");
////            entity.Property(e => e.ChangedByRole).HasMaxLength(20).IsUnicode(false).HasColumnName("changed_by_role");
////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
////            entity.HasOne<Complaint>().WithMany().HasForeignKey(e => e.ComplaintId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_Complaint");
////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ChangedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_User");
////        });

////        modelBuilder.Entity<AccountRestoreRequest>(entity =>
////        {
////            entity.ToTable("Account_Restore_Request");

////            entity.HasKey(e => e.RestoreRequestId)
////                .HasName("PK_Account_Restore_Request");

////            entity.HasIndex(e => e.UserId, "UX_RestoreRequest_OnePendingPerUser")
////                .IsUnique()
////                .HasFilter("[request_status] = 'Pending'");

////            entity.Property(e => e.RestoreRequestId)
////                .HasColumnName("restore_request_id");

////            entity.Property(e => e.UserId)
////                .HasColumnName("user_id");

////            entity.Property(e => e.RequestMessage)
////                .HasMaxLength(1000)
////                .HasColumnName("request_message");

////            entity.Property(e => e.RequestStatus)
////                .HasMaxLength(20)
////                .IsUnicode(false)
////                .HasDefaultValue("Pending")
////                .HasColumnName("request_status");

////            entity.Property(e => e.RequestedAt)
////                .HasColumnType("datetime2(0)")
////                .HasDefaultValueSql("(sysutcdatetime())")
////                .HasColumnName("requested_at");

////            entity.Property(e => e.ReviewedByUserId)
////                .HasColumnName("reviewed_by_user_id");

////            entity.Property(e => e.ReviewedAt)
////                .HasColumnType("datetime2(0)")
////                .HasColumnName("reviewed_at");

////            entity.Property(e => e.AdminRemarks)
////                .HasMaxLength(1000)
////                .HasColumnName("admin_remarks");

////            entity.HasOne(e => e.User)
////                .WithMany(u => u.AccountRestoreRequests)
////                .HasForeignKey(e => e.UserId)
////                .OnDelete(DeleteBehavior.NoAction)
////                .HasConstraintName("FK_RestoreRequest_User");

////            entity.HasOne(e => e.ReviewedByUser)
////                .WithMany(u => u.AccountRestoreRequestsReviewed)
////                .HasForeignKey(e => e.ReviewedByUserId)
////                .OnDelete(DeleteBehavior.NoAction)
////                .HasConstraintName("FK_RestoreRequest_Reviewer");
////        });

////        modelBuilder.Entity<Notification>(entity =>
////        {
////            entity.ToTable("Notification", table =>
////            {
////                table.HasCheckConstraint("CK_Notification_Type", "[notification_type] IN ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder','ClassRescheduled','PaymentRecorded','PaymentConfirmed')");
////                table.HasCheckConstraint("CK_Notification_ReadAt", "([is_read] = 0 AND [read_at] IS NULL) OR ([is_read] = 1 AND [read_at] IS NOT NULL)");
////            });
////            entity.HasKey(e => e.NotificationId).HasName("PK_Notification");
////            entity.HasIndex(e => new { e.UserId, e.DedupeKey }, "UX_Notification_User_Dedupe").IsUnique();
////            entity.HasIndex(e => new { e.UserId, e.IsRead, e.CreatedAt }, "IX_Notification_User_Read_Created");
////            entity.HasIndex(e => e.CreatedAt, "IX_Notification_CreatedAt");
////            entity.Property(e => e.NotificationId).ValueGeneratedOnAdd().HasColumnName("notification_id");
////            entity.Property(e => e.UserId).HasColumnName("user_id");
////            entity.Property(e => e.NotificationType).HasMaxLength(40).IsUnicode(false).HasColumnName("notification_type");
////            entity.Property(e => e.Title).HasMaxLength(160).HasColumnName("title");
////            entity.Property(e => e.Message).HasMaxLength(1000).HasColumnName("message");
////            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
////            entity.Property(e => e.RelatedPaymentId).HasColumnName("related_payment_id");
////            entity.Property(e => e.RelatedClassId).HasColumnName("related_class_id");
////            entity.Property(e => e.IsRead).HasDefaultValue(false).HasColumnName("is_read");
////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
////            entity.Property(e => e.ReadAt).HasColumnType("datetime2(0)").HasColumnName("read_at");
////            entity.Property(e => e.DedupeKey).HasMaxLength(200).IsUnicode(false).HasColumnName("dedupe_key");
////            entity.Property(e => e.ActionRoute).HasMaxLength(80).IsUnicode(false).HasColumnName("action_route");
////            entity.Property(e => e.ActionId).HasColumnName("action_id");
////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.UserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_User");
////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Request");
////            entity.HasOne<Payment>().WithMany().HasForeignKey(e => e.RelatedPaymentId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Payment");
////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedClassId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_ClassRequest");
////        });

////        modelBuilder.Entity<ChatMessage>(entity =>
////        {
////            entity.ToTable("ChatMessage", table =>
////            {
////                table.HasCheckConstraint("CK_ChatMessage_NotSelf", "[sender_user_id] <> [receiver_user_id]");
////                table.HasCheckConstraint("CK_ChatMessage_TextNotEmpty", "LEN(LTRIM(RTRIM([message_text]))) > 0");
////                table.HasCheckConstraint("CK_ChatMessage_ReadAt", "([is_read] = 0 AND [read_at] IS NULL) OR ([is_read] = 1 AND [read_at] IS NOT NULL)");
////            });
////            entity.HasKey(e => e.MessageId).HasName("PK_ChatMessage");
////            entity.Property(e => e.MessageId).ValueGeneratedOnAdd().HasColumnName("message_id");
////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////            entity.Property(e => e.SenderUserId).HasColumnName("sender_user_id");
////            entity.Property(e => e.ReceiverUserId).HasColumnName("receiver_user_id");
////            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
////            entity.Property(e => e.MessageText).HasMaxLength(2000).HasColumnName("message_text");
////            entity.Property(e => e.SentAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("sent_at");
////            entity.Property(e => e.IsRead).HasDefaultValue(false).HasColumnName("is_read");
////            entity.Property(e => e.ReadAt).HasColumnType("datetime2(0)").HasColumnName("read_at");
////            entity.HasIndex(e => new { e.StudentId, e.TutorId, e.SentAt, e.MessageId }, "IX_ChatMessage_Conversation");
////            entity.HasIndex(e => new { e.ReceiverUserId, e.IsRead, e.SentAt }, "IX_ChatMessage_Receiver_Unread");
////            entity.HasIndex(e => new { e.SenderUserId, e.SentAt }, "IX_ChatMessage_Sender");
////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.SenderUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Sender");
////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ReceiverUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Receiver");
////            entity.HasOne<Student>().WithMany().HasForeignKey(e => e.StudentId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Student");
////            entity.HasOne<Tutor>().WithMany().HasForeignKey(e => e.TutorId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Tutor");
////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ChatMessage_Request");
////        });

////        OnModelCreatingPartial(modelBuilder);
////    }

////    partial void OnModelCreatingPartial(ModelBuilder modelBuilder);
////}






































//////using System;
//////using System.Collections.Generic;
//////using Microsoft.EntityFrameworkCore;

//////namespace HouseofTutorAPI.Models;

//////public partial class HouseofTutorContext : DbContext
//////{
//////    public HouseofTutorContext()
//////    {
//////    }

//////    public HouseofTutorContext(DbContextOptions<HouseofTutorContext> options)
//////        : base(options)
//////    {
//////    }

//////    public virtual DbSet<Course> Courses { get; set; }

//////    public virtual DbSet<CourseCode> CourseCodes { get; set; }

//////    public virtual DbSet<CoursePlanSession> CoursePlanSessions { get; set; }

//////    public virtual DbSet<CourseLeaveSettlement> CourseLeaveSettlements { get; set; }

//////    public virtual DbSet<Complaint> Complaints { get; set; }

//////    public virtual DbSet<ComplaintStatusHistory> ComplaintStatusHistories { get; set; }

//////    public virtual DbSet<Feedback> Feedbacks { get; set; }

//////    public virtual DbSet<LtRoom> LtRooms { get; set; }

//////    public virtual DbSet<LtRoomBooking> LtRoomBookings { get; set; }

//////    public virtual DbSet<LtRoomSchedule> LtRoomSchedules { get; set; }

//////    public virtual DbSet<Payment> Payments { get; set; }

//////    public virtual DbSet<ProgrammingLanguage> ProgrammingLanguages { get; set; }

//////    public virtual DbSet<Request> Requests { get; set; }

//////    public virtual DbSet<ClassCancellationRequest> ClassCancellationRequests { get; set; }

//////    public virtual DbSet<RequestCoursePlan> RequestCoursePlans { get; set; }

//////    public virtual DbSet<RequestGroup> RequestGroups { get; set; }

//////    public virtual DbSet<Schedule> Schedules { get; set; }

//////    public virtual DbSet<Student> Students { get; set; }

//////    public virtual DbSet<StudentCourse> StudentCourses { get; set; }

//////    public virtual DbSet<StudentCourseContent> StudentCourseContents { get; set; }

//////    public virtual DbSet<StudentCourseFee> StudentCourseFees { get; set; }

//////    public virtual DbSet<StudentFriend> StudentFriends { get; set; }

//////    public virtual DbSet<StudentSchedule> StudentSchedules { get; set; }

//////    public virtual DbSet<StudyGroup> StudyGroups { get; set; }

//////    public virtual DbSet<StudyGroupInvitation> StudyGroupInvitations { get; set; }

//////    public virtual DbSet<StudyGroupMember> StudyGroupMembers { get; set; }

//////    public virtual DbSet<Tutor> Tutors { get; set; }

//////    public virtual DbSet<TutorCourse> TutorCourses { get; set; }

//////    public virtual DbSet<TutorCourseEvidence> TutorCourseEvidences { get; set; }

//////    public virtual DbSet<TutorCourseRate> TutorCourseRates { get; set; }

//////    public virtual DbSet<TutorPreviousTeacher> TutorPreviousTeachers { get; set; }

//////    public virtual DbSet<TutorCourseProgrammingLanguage> TutorCourseProgrammingLanguages { get; set; }

//////    public virtual DbSet<AccountRestoreRequest> AccountRestoreRequests { get; set; } = null!;
//////    public DbSet<RequestSlot> RequestSlots { get; set; }

//////    public virtual DbSet<ClassReminder> ClassReminders { get; set; } = null!;

//////    public virtual DbSet<Notification> Notifications { get; set; }

//////    public virtual DbSet<ParentStudent> ParentStudents { get; set; }

//////    public virtual DbSet<TutorPaymentAccount> TutorPaymentAccounts { get; set; }

//////    public virtual DbSet<User> Users { get; set; }

//////    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder) { }

//////    protected override void OnModelCreating(ModelBuilder modelBuilder)
//////    {
//////        //modelBuilder.Entity<Course>(entity =>
//////        //{
//////        //    entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AEB9F1622F");

//////        //    entity.ToTable("Course");

//////        //    entity.Property(e => e.CourseId).HasColumnName("course_id");
//////        //    entity.Property(e => e.AdminSetMaxHourlyRate)
//////        //        .HasColumnType("decimal(10, 2)")
//////        //        .HasColumnName("admin_set_max_hourly_rate");
//////        //    entity.Property(e => e.AdminSetMinHourlyRate)
//////        //        .HasColumnType("decimal(10, 2)")
//////        //        .HasColumnName("admin_set_min_hourly_rate");
//////        //    entity.Property(e => e.CourseTitle)
//////        //        .HasMaxLength(100)
//////        //        .IsUnicode(false)
//////        //        .HasColumnName("course_title");
//////        //    entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
//////        //    entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
//////        //    entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
//////        //    entity.Property(e => e.TotalStandardClasses)
//////        //        .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
//////        //        .HasColumnName("total_standard_classes");
//////        //});


//////        modelBuilder.Entity<Course>(entity =>
//////        {
//////            entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AE155F5DF4");

//////            entity.ToTable("Course");

//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.AdminSetMaxHourlyRate)
//////                .HasColumnType("decimal(10, 2)")
//////                .HasColumnName("admin_set_max_hourly_rate");
//////            entity.Property(e => e.AdminSetMinHourlyRate)
//////                .HasColumnType("decimal(10, 2)")
//////                .HasColumnName("admin_set_min_hourly_rate");
//////            entity.Property(e => e.CourseTitle)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("course_title");
//////            entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
//////            entity.Property(e => e.IsProgramming).HasColumnName("is_programming");
//////            entity.Property(e => e.ProgrammingLanguage)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("programming_language");
//////            entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
//////            entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
//////            entity.Property(e => e.TotalStandardClasses)
//////                .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
//////                .HasColumnName("total_standard_classes");
//////        });

//////        modelBuilder.Entity<CourseCode>(entity =>
//////        {
//////            entity.HasKey(e => e.CourseCodeId).HasName("PK__Course_C__ED853DAC522565D9");

//////            entity.ToTable("Course_Code");

//////            entity.HasIndex(e => e.CourseCode1, "IX_CourseCode_Code");

//////            entity.HasIndex(e => new { e.Institute, e.CourseCode1, e.Program }, "UQ_Course_Code").IsUnique();

//////            entity.Property(e => e.CourseCodeId).HasColumnName("course_code_id");
//////            entity.Property(e => e.CourseCode1)
//////                .HasMaxLength(50)
//////                .IsUnicode(false)
//////                .HasColumnName("course_code");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.Description)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("description");
//////            entity.Property(e => e.Institute)
//////                .HasMaxLength(150)
//////                .IsUnicode(false)
//////                .HasColumnName("institute");
//////            entity.Property(e => e.Program)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("program");

//////            entity.HasOne(d => d.Course).WithMany(p => p.CourseCodes)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Course_Co__cours__3DE82FB7");
//////        });

//////        modelBuilder.Entity<CoursePlanSession>(entity =>
//////        {
//////            entity.HasKey(e => e.SessionId).HasName("PK__Course_P__69B13FDCE707B46D");

//////            entity.ToTable("Course_Plan_Session");

//////            entity.HasIndex(e => new { e.PlanId, e.ClassNumber }, "UQ__Course_P__35AC26BE9344BB0B").IsUnique();

//////            entity.Property(e => e.SessionId).HasColumnName("session_id");
//////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
//////            entity.Property(e => e.ClassNumber).HasColumnName("class_number");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.EndTime).HasColumnName("end_time");
//////            entity.Property(e => e.PlanId).HasColumnName("plan_id");
//////            entity.Property(e => e.StartTime).HasColumnName("start_time");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Scheduled")
//////                .HasColumnName("status");
//////            entity.Property(e => e.WeekNumber).HasColumnName("week_number");

//////            entity.HasOne(d => d.Plan).WithMany(p => p.CoursePlanSessions)
//////                .HasForeignKey(d => d.PlanId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Course_Pl__plan___51EF2864");
//////        });

//////        modelBuilder.Entity<Feedback>(entity =>
//////        {
//////            entity.HasKey(e => e.FeedbackId).HasName("PK__Feedback__7A6B2B8C35A2CDED");

//////            entity.ToTable("Feedback");

//////            entity.Property(e => e.FeedbackId).HasColumnName("feedback_id");
//////            entity.Property(e => e.Comment)
//////                .HasMaxLength(255)
//////                .IsUnicode(false)
//////                .HasColumnName("comment");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.FeedbackBy)
//////                .HasMaxLength(20)
//////                .HasColumnName("feedback_by");
//////            entity.Property(e => e.FeedbackDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("feedback_date");
//////            entity.Property(e => e.Rating).HasColumnName("rating");
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//////            entity.HasOne(d => d.Course).WithMany(p => p.Feedbacks)
//////                .HasForeignKey(d => d.CourseId)
//////                .HasConstraintName("FK__Feedback__course__66603565");

//////            entity.HasOne(d => d.Student).WithMany(p => p.Feedbacks)
//////                .HasForeignKey(d => d.StudentId)
//////                .HasConstraintName("FK__Feedback__studen__6477ECF3");

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.Feedbacks)
//////                .HasForeignKey(d => d.TutorId)
//////                .HasConstraintName("FK__Feedback__tutor___656C112C");
//////        });

//////        modelBuilder.Entity<LtRoom>(entity =>
//////        {
//////            entity.HasKey(e => e.LtRoomId).HasName("PK__LT_Room__C7493DA17983D96F");

//////            entity.ToTable("LT_Room");

//////            entity.HasIndex(e => e.RoomName, "UQ__LT_Room__1B7D99CD7085811F").IsUnique();

//////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
//////            entity.Property(e => e.Capacity)
//////                .HasDefaultValue(3)
//////                .HasColumnName("capacity");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.RoomName)
//////                .HasMaxLength(50)
//////                .IsUnicode(false)
//////                .HasColumnName("room_name");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Active")
//////                .HasColumnName("status");
//////        });

//////        modelBuilder.Entity<LtRoomBooking>(entity =>
//////        {
//////            entity.HasKey(e => e.LtBookingId).HasName("PK__LT_Room___4ECCAA7FB90BA073");

//////            entity.ToTable("LT_Room_Booking");

//////            entity.Property(e => e.LtBookingId).HasColumnName("lt_booking_id");
//////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.Day)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("day");
//////            entity.Property(e => e.EndTime).HasColumnName("end_time");
//////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
//////            entity.Property(e => e.StartTime).HasColumnName("start_time");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Booked")
//////                .HasColumnName("status");
//////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//////            entity.HasOne(d => d.Course).WithMany(p => p.LtRoomBookings)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__LT_Room_B__cours__0C50D423");

//////            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomBookings)
//////                .HasForeignKey(d => d.LtRoomId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__LT_Room_B__lt_ro__0A688BB1");

//////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.LtRoomBookings)
//////                .HasForeignKey(d => d.StudyGroupId)
//////                .HasConstraintName("FK__LT_Room_B__study__0D44F85C");

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.LtRoomBookings)
//////                .HasForeignKey(d => d.TutorId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__LT_Room_B__tutor__0B5CAFEA");
//////        });

//////        modelBuilder.Entity<LtRoomSchedule>(entity =>
//////        {
//////            entity.HasKey(e => e.LtScheduleId).HasName("PK__LT_Room___6866EEFA2BF64480");

//////            entity.ToTable("LT_Room_Schedule");

//////            entity.Property(e => e.LtScheduleId).HasColumnName("lt_schedule_id");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.Day)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("day");
//////            entity.Property(e => e.EndDate).HasColumnName("end_date");
//////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
//////            entity.Property(e => e.StartDate).HasColumnName("start_date");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Available")
//////                .HasColumnName("status");
//////            entity.Property(e => e.Time)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("time");

//////            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomSchedules)
//////                .HasForeignKey(d => d.LtRoomId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__LT_Room_S__lt_ro__6BE40491");
//////        });

//////        //modelBuilder.Entity<Payment>(entity =>
//////        //{
//////        //    entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

//////        //    entity.ToTable("Payment");

//////        //    entity.Property(e => e.PaymentId).HasColumnName("payment_id");
//////        //    entity.Property(e => e.Amount)
//////        //        .HasColumnType("decimal(10, 2)")
//////        //        .HasColumnName("amount");
//////        //    entity.Property(e => e.FeeId).HasColumnName("fee_id");
//////        //    entity.Property(e => e.ParentStatus)
//////        //        .HasMaxLength(20)
//////        //        .IsUnicode(false)
//////        //        .HasColumnName("parent_status");
//////        //    entity.Property(e => e.PaymentDate)
//////        //        .HasDefaultValueSql("(getdate())")
//////        //        .HasColumnType("datetime")
//////        //        .HasColumnName("payment_date");
//////        //    entity.Property(e => e.PaymentType)
//////        //        .HasMaxLength(20)
//////        //        .IsUnicode(false)
//////        //        .HasColumnName("payment_type");
//////        //    entity.Property(e => e.Remarks)
//////        //        .HasMaxLength(200)
//////        //        .IsUnicode(false)
//////        //        .HasColumnName("remarks");
//////        //    entity.Property(e => e.TutorStatus)
//////        //        .HasMaxLength(20)
//////        //        .IsUnicode(false)
//////        //        .HasColumnName("tutor_status");

//////        //    entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
//////        //        .HasForeignKey(d => d.FeeId)
//////        //        .HasConstraintName("FK__Payment__fee_id__2645B050");
//////        //});
//////        modelBuilder.Entity<TutorPaymentAccount>(entity =>
//////        {
//////            entity.ToTable("Tutor_Payment_Account");

//////            entity.HasKey(e => e.AccountId);

//////            entity.Property(e => e.AccountId).HasColumnName("account_id");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//////            entity.Property(e => e.BankName)
//////                .HasMaxLength(100).IsUnicode(false)
//////                .HasColumnName("bank_name");

//////            entity.Property(e => e.AccountHolderName)
//////                .HasMaxLength(150).IsUnicode(false)
//////                .HasColumnName("account_holder_name");

//////            entity.Property(e => e.AccountNumber)
//////                .HasMaxLength(50).IsUnicode(false)
//////                .HasColumnName("account_number");

//////            entity.Property(e => e.AccountType)
//////                .HasMaxLength(20).IsUnicode(false)
//////                .HasColumnName("account_type");

//////            entity.Property(e => e.IsActive).HasColumnName("is_active");
//////            entity.Property(e => e.CreatedAt).HasColumnName("created_at");
//////            entity.Property(e => e.UpdatedAt).HasColumnName("updated_at");

//////            entity.HasOne(e => e.Tutor)
//////                .WithMany()
//////                .HasForeignKey(e => e.TutorId)
//////                .OnDelete(DeleteBehavior.Restrict);
//////        });

//////        modelBuilder.Entity<ParentStudent>(entity =>
//////        {
//////            entity.ToTable("Parent_Student");

//////            entity.HasKey(e => e.ParentStudentId);

//////            entity.Property(e => e.ParentStudentId)
//////                .HasColumnName("parent_student_id");

//////            entity.Property(e => e.ParentUserId)
//////                .HasColumnName("parent_user_id");

//////            entity.Property(e => e.StudentId)
//////                .HasColumnName("student_id");

//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("status");

//////            entity.Property(e => e.CreatedAt)
//////                .HasColumnName("created_at");

//////            entity.HasIndex(e => new { e.ParentUserId, e.StudentId })
//////                .IsUnique();
//////        });

//////        modelBuilder.Entity<Payment>(entity =>
//////        {
//////            entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

//////            entity.ToTable("Payment");

//////            entity.Property(e => e.PaymentId).HasColumnName("payment_id");
//////            entity.Property(e => e.Amount)
//////                .HasColumnType("decimal(10, 2)")
//////                .HasColumnName("amount");
//////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
//////            entity.Property(e => e.ParentStatus)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("parent_status");
//////            entity.Property(e => e.PaymentDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("payment_date");
//////            entity.Property(e => e.PaymentType)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("payment_type");
//////            entity.Property(e => e.Remarks)
//////                .HasMaxLength(200)
//////                .IsUnicode(false)
//////                .HasColumnName("remarks");
//////            entity.Property(e => e.TutorStatus)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("tutor_status");

//////            entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
//////                .HasForeignKey(d => d.FeeId)
//////                .HasConstraintName("FK__Payment__fee_id__2645B050");
//////            entity.Property(e => e.SubmittedByUserId)
//////        .HasColumnName("submitted_by_user_id");

//////            entity.Property(e => e.TransactionReference)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("transaction_reference");

//////            entity.Property(e => e.PaymentProofPath)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("payment_proof_path");

//////            entity.Property(e => e.PaymentStatus)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("payment_status")
//////                .HasDefaultValue("Pending");

//////            entity.Property(e => e.RejectionReason)
//////                .HasMaxLength(500)
//////                .HasColumnName("rejection_reason");

//////            entity.Property(e => e.ReviewedAt)
//////                .HasColumnName("reviewed_at")
//////                .HasColumnType("datetime2(0)");

//////            entity.Property(e => e.ReviewedByTutorId)
//////                .HasColumnName("reviewed_by_tutor_id");

//////            entity.Property(e => e.AccountId)
//////                .HasColumnName("account_id");

//////            entity.Property(e => e.PaidToBankName)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("paid_to_bank_name");

//////            entity.Property(e => e.PaidToAccountHolder)
//////                .HasMaxLength(150)
//////                .IsUnicode(false)
//////                .HasColumnName("paid_to_account_holder");

//////            entity.Property(e => e.PaidToAccountNumber)
//////                .HasMaxLength(50)
//////                .IsUnicode(false)
//////                .HasColumnName("paid_to_account_number");

//////            entity.HasOne<TutorPaymentAccount>()
//////                .WithMany()
//////                .HasForeignKey(e => e.AccountId)
//////                .OnDelete(DeleteBehavior.Restrict);

//////            entity.HasOne<User>()
//////                .WithMany()
//////                .HasForeignKey(e => e.SubmittedByUserId)
//////                .OnDelete(DeleteBehavior.Restrict);

//////            entity.HasOne<Tutor>()
//////                .WithMany()
//////                .HasForeignKey(e => e.ReviewedByTutorId)
//////                .OnDelete(DeleteBehavior.Restrict);

//////        });

//////        modelBuilder.Entity<ProgrammingLanguage>(entity =>
//////        {
//////            entity.HasKey(e => e.LanguageId).HasName("PK__Programm__804CF6B324CAF069");

//////            entity.ToTable("Programming_Language");

//////            entity.HasIndex(e => e.LanguageName, "UQ__Programm__9CE823832DBD0393").IsUnique();

//////            entity.Property(e => e.LanguageId).HasColumnName("language_id");
//////            entity.Property(e => e.LanguageName)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("language_name");
//////            entity.Property(e => e.Status)
//////                .HasDefaultValue(true)
//////                .HasColumnName("status");
//////        });

//////        modelBuilder.Entity<Request>(entity =>
//////        {
//////            entity.HasKey(e => e.RequestId).HasName("PK__Request__18D3B90F519F4A7A");

//////            entity.ToTable("Request");

//////            entity.Property(e => e.RequestId).HasColumnName("request_id");
//////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
//////            entity.Property(e => e.OriginalClassDate).HasColumnName("original_class_date");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.Day)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("day");
//////            entity.Property(e => e.LearningDuration).HasColumnName("learning_duration");
//////            entity.Property(e => e.LearningDurationUnit)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("learning_duration_unit");
//////            entity.Property(e => e.LearningMode)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("learning_mode");
//////            entity.Property(e => e.ParentRequestId).HasColumnName("parent_request_id");
//////            entity.Property(e => e.RequestDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("request_date");
//////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
//////            entity.Property(e => e.RequestType)
//////                .HasMaxLength(50)
//////                .IsUnicode(false)
//////                .HasColumnName("request_type");
//////            entity.Property(e => e.ResponseDeadline)
//////                .HasColumnType("datetime")
//////                .HasColumnName("response_deadline");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(50)
//////                .IsUnicode(false);
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");
//////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
//////            entity.Property(e => e.Time)
//////                .HasMaxLength(100)
//////                .IsUnicode(false);
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//////            entity.Property(e => e.TutorSequence).HasColumnName("tutor_sequence");

//////            entity.HasOne(d => d.Course).WithMany(p => p.Requests)
//////                .HasForeignKey(d => d.CourseId)
//////                .HasConstraintName("FK__Request__course___5FB337D6");

//////            entity.HasOne(d => d.RequestGroup).WithMany(p => p.Requests)
//////                .HasForeignKey(d => d.RequestGroupId)
//////                .HasConstraintName("FK_Request_RequestGroup");

//////            entity.HasOne(d => d.Student).WithMany(p => p.Requests)
//////                .HasForeignKey(d => d.StudentId)
//////                .HasConstraintName("FK__Request__student__5DCAEF64");

//////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.Requests)
//////                .HasForeignKey(d => d.StudyGroupId)
//////                .HasConstraintName("FK_Request_Study_Group");

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.Requests)
//////                .HasForeignKey(d => d.TutorId)
//////                .HasConstraintName("FK__Request__tutor_i__5EBF139D");
//////        });

//////        modelBuilder.Entity<RequestCoursePlan>(entity =>
//////        {
//////            entity.HasKey(e => e.PlanId).HasName("PK__Request___BE9F8F1D949AF30C");

//////            entity.ToTable("Request_Course_Plan");

//////            entity.HasIndex(e => e.RequestGroupId, "UQ__Request___30D47C28D307C790").IsUnique();

//////            entity.Property(e => e.PlanId).HasColumnName("plan_id");
//////            entity.Property(e => e.ApprovedByTutorId).HasColumnName("approved_by_tutor_id");
//////            entity.Property(e => e.ApprovedDate)
//////                .HasColumnType("datetime")
//////                .HasColumnName("approved_date");
//////            entity.Property(e => e.ClassDurationMinutes).HasColumnName("class_duration_minutes");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.OriginalClassesPerWeek).HasColumnName("original_classes_per_week");
//////            entity.Property(e => e.OriginalDurationWeeks).HasColumnName("original_duration_weeks");
//////            entity.Property(e => e.PlanType)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("plan_type");
//////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
//////            entity.Property(e => e.RequestedClassesPerWeek).HasColumnName("requested_classes_per_week");
//////            entity.Property(e => e.RequestedDurationWeeks).HasColumnName("requested_duration_weeks");
//////            entity.Property(e => e.StartDate).HasColumnName("start_date");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Pending")
//////                .HasColumnName("status");
//////            entity.Property(e => e.TargetEndDate).HasColumnName("target_end_date");
//////            entity.Property(e => e.TotalClasses).HasColumnName("total_classes");
//////            entity.Property(e => e.TutorRemarks)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("tutor_remarks");

//////            entity.HasOne(d => d.ApprovedByTutor).WithMany(p => p.RequestCoursePlans)
//////                .HasForeignKey(d => d.ApprovedByTutorId)
//////                .HasConstraintName("FK_RequestCoursePlan_Tutor");

//////            entity.HasOne(d => d.RequestGroup).WithOne(p => p.RequestCoursePlan)
//////                .HasForeignKey<RequestCoursePlan>(d => d.RequestGroupId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Request_C__reque__43A1090D");
//////        });

//////        modelBuilder.Entity<RequestGroup>(entity =>
//////        {
//////            entity.HasKey(e => e.RequestGroupId).HasName("PK__Request___30D47C2981974292");

//////            entity.ToTable("Request_Group");

//////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.CurrentRequestId).HasColumnName("current_request_id");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(30)
//////                .IsUnicode(false)
//////                .HasColumnName("status");
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");

//////            entity.HasOne(d => d.Course).WithMany(p => p.RequestGroups)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Request_G__cours__51300E55");

//////            entity.HasOne(d => d.Student).WithMany(p => p.RequestGroups)
//////                .HasForeignKey(d => d.StudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Request_G__stude__503BEA1C");
//////        });

//////        modelBuilder.Entity<Schedule>(entity =>
//////        {
//////            entity.HasKey(e => e.ScheduleId).HasName("PK__Schedule__C46A8A6FEF990444");

//////            entity.ToTable("Schedule");

//////            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
//////            entity.Property(e => e.Day)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("day");
//////            entity.Property(e => e.EndDate).HasColumnName("end_date");
//////            entity.Property(e => e.StartDate).HasColumnName("start_date");
//////            entity.Property(e => e.Time)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("time");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//////            entity.Property(e => e.Type)
//////                .HasMaxLength(50)
//////                .IsUnicode(false);

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.Schedules)
//////                .HasForeignKey(d => d.TutorId)
//////                .HasConstraintName("FK__Schedule__tutor___5629CD9C");
//////        });

//////        modelBuilder.Entity<Student>(entity =>
//////        {
//////            entity.HasKey(e => e.StudentId).HasName("PK__Student__2A33069A6C1D77D6");

//////            entity.ToTable("Student");

//////            entity.Property(e => e.StudentId).HasColumnName("student_id");
//////            entity.Property(e => e.FatherCnic)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("Father_Cnic");
//////            entity.Property(e => e.FeeResponsibility)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("fee_responsibility");
//////            entity.Property(e => e.Location)
//////                .IsUnicode(false)
//////                .HasColumnName("location");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("status");
//////            entity.Property(e => e.UserId).HasColumnName("user_id");

//////            entity.HasOne(d => d.User).WithMany(p => p.Students)
//////                .HasForeignKey(d => d.UserId)
//////                .HasConstraintName("FK__Student__user_id__5165187F");
//////        });

//////        modelBuilder.Entity<StudentCourse>(entity =>
//////        {
//////            entity.HasKey(e => new { e.StudentId, e.CourseId })
//////                .HasName("PK__Student___D2C2E9E09DC4D622");

//////            entity.ToTable("Student_Course");

//////            entity.Property(e => e.StudentId)
//////                .HasColumnName("student_id");

//////            entity.Property(e => e.CourseId)
//////                .HasColumnName("course_id");

//////            entity.Property(e => e.Grade)
//////                .HasMaxLength(10)
//////                .IsUnicode(false)
//////                .HasColumnName("grade");

//////            entity.Property(e => e.PreferredLanguageId)
//////                .HasColumnName("preferred_language_id");

//////            // =========================================
//////            // STUDENT COURSE ENROLLMENT PLAN COLUMNS
//////            // =========================================

//////            entity.Property(e => e.SelectedPlanType)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("selected_plan_type");

//////            entity.Property(e => e.SelectedDurationWeeks)
//////                .HasColumnName("selected_duration_weeks");

//////            entity.Property(e => e.SelectedClassesPerWeek)
//////                .HasColumnName("selected_classes_per_week");

//////            entity.Property(e => e.SelectedTotalClasses)
//////                .HasColumnName("selected_total_classes");

//////            // =========================================
//////            // RELATIONSHIPS
//////            // =========================================

//////            entity.HasOne(d => d.Course)
//////                .WithMany(p => p.StudentCourses)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Student_C__cours__72C60C4A");

//////            entity.HasOne(d => d.PreferredLanguage)
//////                .WithMany(p => p.StudentCourses)
//////                .HasForeignKey(d => d.PreferredLanguageId)
//////                .HasConstraintName("FK_StudentCourse_Language");
//////        });

//////        modelBuilder.Entity<StudentCourseContent>(entity =>
//////        {
//////            entity.HasKey(e => e.ContentId).HasName("PK__Student___655FE5105D0E97CF");

//////            entity.ToTable("Student_Course_Content");

//////            entity.Property(e => e.ContentId).HasColumnName("content_id");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.Description)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("description");
//////            entity.Property(e => e.FileName)
//////                .HasMaxLength(255)
//////                .IsUnicode(false)
//////                .HasColumnName("file_name");
//////            entity.Property(e => e.FilePath)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("file_path");
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");
//////            entity.Property(e => e.Title)
//////                .HasMaxLength(150)
//////                .IsUnicode(false)
//////                .HasColumnName("title");
//////            entity.Property(e => e.UploadedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("uploaded_date");

//////            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseContents)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Student_C__cours__56E8E7AB");

//////            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseContents)
//////                .HasForeignKey(d => d.StudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Student_C__stude__55F4C372");
//////        });

//////        modelBuilder.Entity<StudentCourseFee>(entity =>
//////        {
//////            entity.HasKey(e => e.FeeId).HasName("PK__Student___A19C8AFB7090B923");

//////            entity.ToTable("Student_Course_Fee");

//////            entity.HasIndex(e => new { e.StudentId, e.TutorId, e.CourseId }, "UQ__Student___80B1FDBC799B4612").IsUnique();

//////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.FeeResponsibility)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Parent")
//////                .HasColumnName("fee_responsibility");
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");
//////            entity.Property(e => e.TotalFee)
//////                .HasColumnType("decimal(10, 2)")
//////                .HasColumnName("total_fee");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//////            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseFees)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Student_C__cours__22751F6C");

//////            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseFees)
//////                .HasForeignKey(d => d.StudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Student_C__stude__208CD6FA");

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.StudentCourseFees)
//////                .HasForeignKey(d => d.TutorId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Student_C__tutor__2180FB33");
//////        });

//////        modelBuilder.Entity<StudentFriend>(entity =>
//////        {
//////            entity.HasKey(e => e.FriendshipId).HasName("PK__Student___BC802BCFF5EB167E");

//////            entity.ToTable("Student_Friend");

//////            entity.Property(e => e.FriendshipId).HasColumnName("friendship_id");
//////            entity.Property(e => e.AcceptedDate)
//////                .HasColumnType("datetime")
//////                .HasColumnName("accepted_date");
//////            entity.Property(e => e.FriendStudentId).HasColumnName("friend_student_id");
//////            entity.Property(e => e.RequestedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("requested_date");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Pending")
//////                .HasColumnName("status");
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");

//////            entity.HasOne(d => d.FriendStudent).WithMany(p => p.StudentFriendFriendStudents)
//////                .HasForeignKey(d => d.FriendStudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Student_F__frien__72910220");

//////            entity.HasOne(d => d.Student).WithMany(p => p.StudentFriendStudents)
//////                .HasForeignKey(d => d.StudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Student_F__stude__719CDDE7");
//////        });

//////        modelBuilder.Entity<StudentSchedule>(entity =>
//////        {
//////            entity.HasKey(e => e.ScheduleId).HasName("PK__Student___C46A8A6FA77E8ECE");

//////            entity.ToTable("Student_Schedule");

//////            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
//////            entity.Property(e => e.Day)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("day");
//////            entity.Property(e => e.EndDate).HasColumnName("end_date");
//////            entity.Property(e => e.StartDate).HasColumnName("start_date");
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");
//////            entity.Property(e => e.Time)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("time");
//////            entity.Property(e => e.Type)
//////                .HasMaxLength(50)
//////                .IsUnicode(false);

//////            entity.HasOne(d => d.Student).WithMany(p => p.StudentSchedules)
//////                .HasForeignKey(d => d.StudentId)
//////                .HasConstraintName("FK__Student_S__stude__6D0D32F4");
//////        });

//////        modelBuilder.Entity<StudyGroup>(entity =>
//////        {
//////            entity.HasKey(e => e.StudyGroupId).HasName("PK__Study_Gr__2471BA04515DEE7C");

//////            entity.ToTable("Study_Group");

//////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.CreatedByStudentId).HasColumnName("created_by_student_id");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.GroupName)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("group_name");
//////            entity.Property(e => e.MaxStudents)
//////                .HasDefaultValue(10)
//////                .HasColumnName("max_students");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Open")
//////                .HasColumnName("status");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//////            entity.HasOne(d => d.Course).WithMany(p => p.StudyGroups)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Study_Gro__cours__7B264821");

//////            entity.HasOne(d => d.CreatedByStudent).WithMany(p => p.StudyGroups)
//////                .HasForeignKey(d => d.CreatedByStudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Study_Gro__creat__7A3223E8");

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.StudyGroups)
//////                .HasForeignKey(d => d.TutorId)
//////                .HasConstraintName("FK__Study_Gro__tutor__7C1A6C5A");
//////        });

//////        modelBuilder.Entity<StudyGroupInvitation>(entity =>
//////        {
//////            entity.HasKey(e => e.InvitationId).HasName("PK__Study_Gr__94B74D7CA40D19B2");

//////            entity.ToTable("Study_Group_Invitation");

//////            entity.Property(e => e.InvitationId).HasColumnName("invitation_id");
//////            entity.Property(e => e.InvitationDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("invitation_date");
//////            entity.Property(e => e.InvitedByStudentId).HasColumnName("invited_by_student_id");
//////            entity.Property(e => e.InvitedStudentId).HasColumnName("invited_student_id");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Pending")
//////                .HasColumnName("status");
//////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

//////            entity.HasOne(d => d.InvitedByStudent).WithMany(p => p.StudyGroupInvitationInvitedByStudents)
//////                .HasForeignKey(d => d.InvitedByStudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Study_Gro__invit__2057CCD0");

//////            entity.HasOne(d => d.InvitedStudent).WithMany(p => p.StudyGroupInvitationInvitedStudents)
//////                .HasForeignKey(d => d.InvitedStudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Study_Gro__invit__1F63A897");

//////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupInvitations)
//////                .HasForeignKey(d => d.StudyGroupId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Study_Gro__study__1E6F845E");
//////        });

//////        modelBuilder.Entity<StudyGroupMember>(entity =>
//////        {
//////            entity.HasKey(e => e.GroupMemberId).HasName("PK__Study_Gr__F3C66B8C02A9B3E4");

//////            entity.ToTable("Study_Group_Member");

//////            entity.HasIndex(e => new { e.StudyGroupId, e.StudentId }, "UQ__Study_Gr__96D28A6CDBC8BD28").IsUnique();

//////            entity.Property(e => e.GroupMemberId).HasColumnName("group_member_id");
//////            entity.Property(e => e.JoinedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("joined_date");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Active")
//////                .HasColumnName("status");
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");
//////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

//////            entity.HasOne(d => d.Student).WithMany(p => p.StudyGroupMembers)
//////                .HasForeignKey(d => d.StudentId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Study_Gro__stude__04AFB25B");

//////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupMembers)
//////                .HasForeignKey(d => d.StudyGroupId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Study_Gro__study__03BB8E22");
//////        });

//////        modelBuilder.Entity<Tutor>(entity =>
//////        {
//////            entity.HasKey(e => e.TutorId).HasName("PK__Tutor__50DE5D0142BF8F72");

//////            entity.ToTable("Tutor");

//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//////            entity.Property(e => e.Experience).HasColumnName("experience");
//////            entity.Property(e => e.Location)
//////                .IsUnicode(false)
//////                .HasColumnName("location");
//////            entity.Property(e => e.Qualification)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("qualification");
//////            entity.Property(e => e.Radius).HasColumnName("radius");
//////            entity.Property(e => e.Status)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("status");
//////            entity.Property(e => e.TeachingMode)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("teaching_mode");
//////            entity.Property(e => e.UserId).HasColumnName("user_id");

//////            entity.HasOne(d => d.User).WithMany(p => p.Tutors)
//////                .HasForeignKey(d => d.UserId)
//////                .HasConstraintName("FK__Tutor__user_id__4E88ABD4");
//////        });

//////        modelBuilder.Entity<TutorCourse>(entity =>
//////        {
//////            entity.HasKey(e => new { e.TutorId, e.CourseId }).HasName("PK__Tutor_Co__A82FB27BA4857372");

//////            entity.ToTable("Tutor_Course");

//////            entity.HasIndex(e => e.GradeVerificationStatus, "IX_TutorCourse_Verification");

//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.CompletedDate)
//////                .HasColumnType("datetime")
//////                .HasColumnName("completed_date");
//////            entity.Property(e => e.Grade)
//////                .HasMaxLength(10)
//////                .IsUnicode(false)
//////                .HasColumnName("grade");
//////            entity.Property(e => e.GradeVerificationStatus)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Pending")
//////                .HasColumnName("grade_verification_status");
//////            entity.Property(e => e.Institute)
//////                .HasMaxLength(150)
//////                .IsUnicode(false)
//////                .HasColumnName("institute");
//////            entity.Property(e => e.IsCompleted).HasColumnName("is_completed");
//////            entity.Property(e => e.LabCompleted).HasColumnName("lab_completed");
//////            entity.Property(e => e.VerificationRemarks)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("verification_remarks");
//////            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
//////            entity.Property(e => e.VerifiedDate)
//////                .HasColumnType("datetime")
//////                .HasColumnName("verified_date");

//////            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourses)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Tutor_Cou__cours__59FA5E80");

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourses)
//////                .HasForeignKey(d => d.TutorId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Tutor_Cou__tutor__59063A47");

//////            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourses)
//////                .HasForeignKey(d => d.VerifiedBy)
//////                .HasConstraintName("FK_TutorCourse_VerifiedBy");
//////        });

//////        modelBuilder.Entity<TutorCourseEvidence>(entity =>
//////        {
//////            entity.HasKey(e => e.EvidenceId).HasName("PK__Tutor_Co__C59A788E1101AD43");

//////            entity.ToTable("Tutor_Course_Evidence");

//////            entity.HasIndex(e => e.VerificationStatus, "IX_CourseEvidence_Status");

//////            entity.Property(e => e.EvidenceId).HasColumnName("evidence_id");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.EvidenceType)
//////                .HasMaxLength(30)
//////                .IsUnicode(false)
//////                .HasColumnName("evidence_type");
//////            entity.Property(e => e.FileName)
//////                .HasMaxLength(255)
//////                .IsUnicode(false)
//////                .HasColumnName("file_name");
//////            entity.Property(e => e.FilePath)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("file_path");
//////            entity.Property(e => e.Remarks)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("remarks");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//////            entity.Property(e => e.UploadedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("uploaded_date");
//////            entity.Property(e => e.VerificationStatus)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Pending")
//////                .HasColumnName("verification_status");
//////            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
//////            entity.Property(e => e.VerifiedDate)
//////                .HasColumnType("datetime")
//////                .HasColumnName("verified_date");

//////            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourseEvidences)
//////                .HasForeignKey(d => d.VerifiedBy)
//////                .HasConstraintName("FK__Tutor_Cou__verif__2F9A1060");

//////            entity.HasOne(d => d.TutorCourse).WithMany(p => p.TutorCourseEvidences)
//////                .HasForeignKey(d => new { d.TutorId, d.CourseId })
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Tutor_Course_Evi__2EA5EC27");
//////        });

//////        modelBuilder.Entity<TutorCourseRate>(entity =>
//////        {
//////            entity.HasKey(e => e.RateId).HasName("PK__Tutor_Co__75920B42B74529C1");

//////            entity.ToTable("Tutor_Course_Rate");

//////            entity.Property(e => e.RateId).HasColumnName("rate_id");
//////            entity.Property(e => e.AdminSetMaxHourlyRate)
//////                .HasColumnType("decimal(10, 2)")
//////                .HasColumnName("admin_set_max_hourly_rate");
//////            entity.Property(e => e.AdminSetMinHourlyRate)
//////                .HasColumnType("decimal(10, 2)")
//////                .HasColumnName("admin_set_min_hourly_rate");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.HourlyRate)
//////                .HasColumnType("decimal(10, 2)")
//////                .HasColumnName("hourly_rate");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//////            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourseRates)
//////                .HasForeignKey(d => d.CourseId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Tutor_Cou__cours__1BC821DD");

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourseRates)
//////                .HasForeignKey(d => d.TutorId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Tutor_Cou__tutor__1AD3FDA4");
//////        });

//////        modelBuilder.Entity<TutorPreviousTeacher>(entity =>
//////        {
//////            entity.HasKey(e => e.PreviousTeacherId).HasName("PK__Tutor_Pr__E6BA194949C9F9DB");

//////            entity.ToTable("Tutor_Previous_Teacher");

//////            entity.HasIndex(e => e.TeacherName, "IX_PreviousTeacher_Name");

//////            entity.Property(e => e.PreviousTeacherId).HasColumnName("previous_teacher_id");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(getdate())")
//////                .HasColumnType("datetime")
//////                .HasColumnName("created_date");
//////            entity.Property(e => e.Description)
//////                .HasMaxLength(500)
//////                .IsUnicode(false)
//////                .HasColumnName("description");
//////            entity.Property(e => e.Institute)
//////                .HasMaxLength(150)
//////                .IsUnicode(false)
//////                .HasColumnName("institute");
//////            entity.Property(e => e.StudyYear).HasColumnName("study_year");
//////            entity.Property(e => e.TeacherName)
//////                .HasMaxLength(150)
//////                .IsUnicode(false)
//////                .HasColumnName("teacher_name");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

//////            entity.HasOne(d => d.Course).WithMany(p => p.TutorPreviousTeachers)
//////                .HasForeignKey(d => d.CourseId)
//////                .HasConstraintName("FK__Tutor_Pre__cours__29E1370A");

//////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorPreviousTeachers)
//////                .HasForeignKey(d => d.TutorId)
//////                .OnDelete(DeleteBehavior.ClientSetNull)
//////                .HasConstraintName("FK__Tutor_Pre__tutor__28ED12D1");
//////        });

//////        modelBuilder.Entity<User>(entity =>
//////        {
//////            entity.HasKey(e => e.UserId).HasName("PK__Users__B9BE370FAAD384A7");

//////            entity.HasIndex(e => e.Email, "UQ__Users__AB6E6164B2DCE846").IsUnique();

//////            entity.Property(e => e.UserId).HasColumnName("user_id");
//////            entity.Property(e => e.Cnic)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("cnic");
//////            entity.Property(e => e.Email)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("email");
//////            entity.Property(e => e.FullName)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("full_name");
//////            entity.Property(e => e.Password)
//////                .HasMaxLength(100)
//////                .IsUnicode(false)
//////                .HasColumnName("password");
//////            entity.Property(e => e.Phone)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("phone");
//////            entity.Property(e => e.Role)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("role");

//////            entity.Property(e => e.AccountStatus)
//////               .HasMaxLength(20)
//////               .IsUnicode(false)
//////               .HasDefaultValue("Active")
//////               .HasColumnName("account_status");

//////            entity.Property(e => e.AccountStatusChangedAt)
//////                .HasColumnType("datetime2(0)")
//////                .HasDefaultValueSql("(sysutcdatetime())")
//////                .HasColumnName("account_status_changed_at");
//////        });

//////        modelBuilder.Entity<RequestSlot>(entity =>
//////        {
//////            entity.ToTable("Request_Slot");

//////            entity.HasKey(e => e.RequestSlotId);

//////            entity.Property(e => e.RequestSlotId)
//////                .HasColumnName("request_slot_id");

//////            entity.Property(e => e.RequestId)
//////                .HasColumnName("request_id");

//////            entity.Property(e => e.Day)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("day");

//////            entity.Property(e => e.StartTime)
//////                .HasColumnType("time")
//////                .HasColumnName("start_time");

//////            entity.Property(e => e.EndTime)
//////                .HasColumnType("time")
//////                .HasColumnName("end_time");

//////            entity.Property(e => e.CreatedDate)
//////                .HasDefaultValueSql("(GETDATE())")
//////                .HasColumnName("created_date");

//////            entity.HasOne(e => e.Request)
//////                .WithMany()
//////                .HasForeignKey(e => e.RequestId);
//////        });

//////        modelBuilder.Entity<TutorCourseProgrammingLanguage>(entity =>
//////        {
//////            entity.ToTable("Tutor_Course_Programming_Language");

//////            // Composite Primary Key
//////            entity.HasKey(x => new
//////            {
//////                x.TutorId,
//////                x.CourseId,
//////                x.LanguageId
//////            });

//////            entity.Property(x => x.TutorId)
//////                .HasColumnName("tutor_id");

//////            entity.Property(x => x.CourseId)
//////                .HasColumnName("course_id");

//////            entity.Property(x => x.LanguageId)
//////                .HasColumnName("language_id");

//////            // Relationship with TutorCourse
//////            entity.HasOne(x => x.TutorCourse)
//////                .WithMany()
//////                .HasForeignKey(x => new
//////                {
//////                    x.TutorId,
//////                    x.CourseId
//////                });

//////            // Relationship with ProgrammingLanguage
//////            entity.HasOne(x => x.Language)
//////                .WithMany()
//////                .HasForeignKey(x => x.LanguageId);
//////        });

//////        modelBuilder.Entity<CourseLeaveSettlement>(entity =>
//////        {
//////            entity.ToTable("Course_Leave_Settlement");
//////            entity.HasKey(e => e.SettlementId).HasName("PK_Course_Leave_Settlement");

//////            entity.HasIndex(e => e.RequestGroupId, "UX_CourseLeave_RequestGroup").IsUnique();

//////            entity.Property(e => e.SettlementId)
//////                .ValueGeneratedOnAdd()
//////                .HasColumnName("settlement_id");
//////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
//////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
//////            entity.Property(e => e.StudentId).HasColumnName("student_id");
//////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
//////            entity.Property(e => e.CourseId).HasColumnName("course_id");
//////            entity.Property(e => e.InitiatedByUserId).HasColumnName("initiated_by_user_id");
//////            entity.Property(e => e.InitiatedByRole)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasColumnName("initiated_by_role");
//////            entity.Property(e => e.CompletedClassCount).HasColumnName("completed_class_count");
//////            entity.Property(e => e.CompletedHours)
//////                .HasPrecision(10, 2)
//////                .HasColumnName("completed_hours");
//////            entity.Property(e => e.HourlyRate)
//////                .HasPrecision(10, 2)
//////                .HasColumnName("hourly_rate");
//////            entity.Property(e => e.PayableAmount)
//////                .HasPrecision(10, 2)
//////                .HasColumnName("payable_amount");
//////            entity.Property(e => e.CreatedDate)
//////                .HasColumnType("datetime2(0)")
//////                .HasColumnName("created_date");

//////            entity.HasOne<RequestGroup>()
//////                .WithMany()
//////                .HasForeignKey(e => e.RequestGroupId)
//////                .OnDelete(DeleteBehavior.NoAction)
//////                .HasConstraintName("FK_CourseLeave_RequestGroup");
//////            entity.HasOne<StudentCourseFee>()
//////                .WithMany()
//////                .HasForeignKey(e => e.FeeId)
//////                .OnDelete(DeleteBehavior.NoAction)
//////                .HasConstraintName("FK_CourseLeave_Fee");
//////            entity.HasOne<Course>()
//////                .WithMany()
//////                .HasForeignKey(e => e.CourseId)
//////                .OnDelete(DeleteBehavior.NoAction)
//////                .HasConstraintName("FK_CourseLeave_Course");
//////            entity.HasOne<Student>()
//////                .WithMany()
//////                .HasForeignKey(e => e.StudentId)
//////                .OnDelete(DeleteBehavior.NoAction)
//////                .HasConstraintName("FK_CourseLeave_Student");
//////            entity.HasOne<Tutor>()
//////                .WithMany()
//////                .HasForeignKey(e => e.TutorId)
//////                .OnDelete(DeleteBehavior.NoAction)
//////                .HasConstraintName("FK_CourseLeave_Tutor");
//////            entity.HasOne<User>()
//////                .WithMany()
//////                .HasForeignKey(e => e.InitiatedByUserId)
//////                .OnDelete(DeleteBehavior.NoAction)
//////                .HasConstraintName("FK_CourseLeave_User");
//////        });

//////        modelBuilder.Entity<Complaint>(entity =>
//////        {
//////            entity.ToTable("Complaint", table =>
//////            {
//////                table.HasCheckConstraint("CK_Complaint_Status", "[status] IN ('Pending','UnderReview','Resolved','Rejected')");
//////                table.HasCheckConstraint("CK_Complaint_NoSelfComplaint", "[complainant_user_id] <> [accused_user_id]");
//////                table.HasCheckConstraint("CK_Complaint_Reason", "[complaint_reason] IN ('Misbehavior / Misconduct','Unprofessional Behavior','Payment Issues','Attendance Issues','Harassment / Inappropriate Behavior','Violation of Terms and Conditions','Communication Issues','Other')");
//////                table.HasCheckConstraint("CK_Complaint_OtherReason", "([complaint_reason] <> 'Other' AND [other_reason] IS NULL) OR ([complaint_reason] = 'Other' AND [other_reason] IS NOT NULL AND LEN(LTRIM(RTRIM([other_reason]))) > 0)");
//////            });
//////            entity.HasKey(e => e.ComplaintId).HasName("PK_Complaint");
//////            entity.HasIndex(e => new { e.ComplainantUserId, e.CreatedAt }, "IX_Complaint_Complainant_CreatedAt");
//////            entity.HasIndex(e => new { e.Status, e.CreatedAt }, "IX_Complaint_Status_CreatedAt");
//////            entity.HasIndex(e => new { e.AccusedUserId, e.CreatedAt }, "IX_Complaint_Accused_CreatedAt");
//////            entity.HasIndex(e => e.RelatedRequestId, "IX_Complaint_RelatedRequestId");
//////            entity.HasIndex(e => new { e.ComplainantUserId, e.AccusedUserId, e.RelatedRequestId, e.CreatedAt }, "IX_Complaint_DuplicateCheck");

//////            entity.Property(e => e.ComplaintId).ValueGeneratedOnAdd().HasColumnName("complaint_id");
//////            entity.Property(e => e.ComplainantUserId).HasColumnName("complainant_user_id");
//////            entity.Property(e => e.AccusedUserId).HasColumnName("accused_user_id");
//////            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
//////            entity.Property(e => e.ComplaintReason).HasMaxLength(80).IsUnicode(false).HasColumnName("complaint_reason");
//////            entity.Property(e => e.OtherReason).HasMaxLength(200).HasColumnName("other_reason");
//////            entity.Property(e => e.ComplaintDescription).HasMaxLength(4000).HasColumnName("complaint_description");
//////            entity.Property(e => e.Status).HasMaxLength(20).IsUnicode(false).HasDefaultValue("Pending").HasColumnName("status");
//////            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
//////            entity.Property(e => e.ReviewedByUserId).HasColumnName("reviewed_by_user_id");
//////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
//////            entity.Property(e => e.UpdatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("updated_at");
//////            entity.Property(e => e.ResolvedAt).HasColumnType("datetime2(0)").HasColumnName("resolved_at");

//////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ComplainantUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Complainant");
//////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.AccusedUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Accused");
//////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ReviewedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Reviewer");
//////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Request");
//////        });

//////        modelBuilder.Entity<ComplaintStatusHistory>(entity =>
//////        {
//////            entity.ToTable("Complaint_Status_History", table =>
//////            {
//////                table.HasCheckConstraint("CK_ComplaintHistory_NewStatus", "[new_status] IN ('Pending','UnderReview','Resolved','Rejected')");
//////                table.HasCheckConstraint("CK_ComplaintHistory_PreviousStatus", "[previous_status] IS NULL OR [previous_status] IN ('Pending','UnderReview','Resolved','Rejected')");
//////                table.HasCheckConstraint("CK_ComplaintHistory_ActorRole", "[changed_by_role] IN ('Student','Tutor','Admin')");
//////            });
//////            entity.HasKey(e => e.ComplaintStatusHistoryId).HasName("PK_Complaint_Status_History");
//////            entity.HasIndex(e => new { e.ComplaintId, e.CreatedAt }, "IX_Complaint_Status_History_Complaint_CreatedAt");
//////            entity.Property(e => e.ComplaintStatusHistoryId).ValueGeneratedOnAdd().HasColumnName("complaint_status_history_id");
//////            entity.Property(e => e.ComplaintId).HasColumnName("complaint_id");
//////            entity.Property(e => e.PreviousStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("previous_status");
//////            entity.Property(e => e.NewStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("new_status");
//////            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
//////            entity.Property(e => e.ChangedByUserId).HasColumnName("changed_by_user_id");
//////            entity.Property(e => e.ChangedByRole).HasMaxLength(20).IsUnicode(false).HasColumnName("changed_by_role");
//////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
//////            entity.HasOne<Complaint>().WithMany().HasForeignKey(e => e.ComplaintId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_Complaint");
//////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ChangedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_User");
//////        });

//////        modelBuilder.Entity<AccountRestoreRequest>(entity =>
//////        {
//////            entity.ToTable("Account_Restore_Request");

//////            entity.HasKey(e => e.RestoreRequestId)
//////                .HasName("PK_Account_Restore_Request");

//////            entity.HasIndex(e => e.UserId, "UX_RestoreRequest_OnePendingPerUser")
//////                .IsUnique()
//////                .HasFilter("[request_status] = 'Pending'");

//////            entity.Property(e => e.RestoreRequestId)
//////                .HasColumnName("restore_request_id");

//////            entity.Property(e => e.UserId)
//////                .HasColumnName("user_id");

//////            entity.Property(e => e.RequestMessage)
//////                .HasMaxLength(1000)
//////                .HasColumnName("request_message");

//////            entity.Property(e => e.RequestStatus)
//////                .HasMaxLength(20)
//////                .IsUnicode(false)
//////                .HasDefaultValue("Pending")
//////                .HasColumnName("request_status");

//////            entity.Property(e => e.RequestedAt)
//////                .HasColumnType("datetime2(0)")
//////                .HasDefaultValueSql("(sysutcdatetime())")
//////                .HasColumnName("requested_at");

//////            entity.Property(e => e.ReviewedByUserId)
//////                .HasColumnName("reviewed_by_user_id");

//////            entity.Property(e => e.ReviewedAt)
//////                .HasColumnType("datetime2(0)")
//////                .HasColumnName("reviewed_at");

//////            entity.Property(e => e.AdminRemarks)
//////                .HasMaxLength(1000)
//////                .HasColumnName("admin_remarks");

//////            entity.HasOne(e => e.User)
//////                .WithMany(u => u.AccountRestoreRequests)
//////                .HasForeignKey(e => e.UserId)
//////                .OnDelete(DeleteBehavior.NoAction)
//////                .HasConstraintName("FK_RestoreRequest_User");

//////            entity.HasOne(e => e.ReviewedByUser)
//////                .WithMany(u => u.AccountRestoreRequestsReviewed)
//////                .HasForeignKey(e => e.ReviewedByUserId)
//////                .OnDelete(DeleteBehavior.NoAction)
//////                .HasConstraintName("FK_RestoreRequest_Reviewer");
//////        });

//////        modelBuilder.Entity<Notification>(entity =>
//////        {
//////            entity.ToTable("Notification", table =>
//////            {
//////                table.HasCheckConstraint("CK_Notification_Type", "[notification_type] IN ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder','ClassRescheduled','PaymentRecorded','PaymentConfirmed')");
//////                table.HasCheckConstraint("CK_Notification_ReadAt", "([is_read] = 0 AND [read_at] IS NULL) OR ([is_read] = 1 AND [read_at] IS NOT NULL)");
//////            });
//////            entity.HasKey(e => e.NotificationId).HasName("PK_Notification");
//////            entity.HasIndex(e => new { e.UserId, e.DedupeKey }, "UX_Notification_User_Dedupe").IsUnique();
//////            entity.HasIndex(e => new { e.UserId, e.IsRead, e.CreatedAt }, "IX_Notification_User_Read_Created");
//////            entity.HasIndex(e => e.CreatedAt, "IX_Notification_CreatedAt");
//////            entity.Property(e => e.NotificationId).ValueGeneratedOnAdd().HasColumnName("notification_id");
//////            entity.Property(e => e.UserId).HasColumnName("user_id");
//////            entity.Property(e => e.NotificationType).HasMaxLength(40).IsUnicode(false).HasColumnName("notification_type");
//////            entity.Property(e => e.Title).HasMaxLength(160).HasColumnName("title");
//////            entity.Property(e => e.Message).HasMaxLength(1000).HasColumnName("message");
//////            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
//////            entity.Property(e => e.RelatedPaymentId).HasColumnName("related_payment_id");
//////            entity.Property(e => e.RelatedClassId).HasColumnName("related_class_id");
//////            entity.Property(e => e.IsRead).HasDefaultValue(false).HasColumnName("is_read");
//////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
//////            entity.Property(e => e.ReadAt).HasColumnType("datetime2(0)").HasColumnName("read_at");
//////            entity.Property(e => e.DedupeKey).HasMaxLength(200).IsUnicode(false).HasColumnName("dedupe_key");
//////            entity.Property(e => e.ActionRoute).HasMaxLength(80).IsUnicode(false).HasColumnName("action_route");
//////            entity.Property(e => e.ActionId).HasColumnName("action_id");
//////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.UserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_User");
//////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Request");
//////            entity.HasOne<Payment>().WithMany().HasForeignKey(e => e.RelatedPaymentId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Payment");
//////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedClassId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_ClassRequest");
//////        });

//////        OnModelCreatingPartial(modelBuilder);
//////    }

//////    partial void OnModelCreatingPartial(ModelBuilder modelBuilder);
//////}





































////////using System;
////////using System.Collections.Generic;
////////using Microsoft.EntityFrameworkCore;

////////namespace HouseofTutorAPI.Models;

////////public partial class HouseofTutorContext : DbContext
////////{
////////    public HouseofTutorContext()
////////    {
////////    }

////////    public HouseofTutorContext(DbContextOptions<HouseofTutorContext> options)
////////        : base(options)
////////    {
////////    }

////////    public virtual DbSet<Course> Courses { get; set; }

////////    public virtual DbSet<CourseCode> CourseCodes { get; set; }

////////    public virtual DbSet<CoursePlanSession> CoursePlanSessions { get; set; }

////////    public virtual DbSet<CourseLeaveSettlement> CourseLeaveSettlements { get; set; }

////////    public virtual DbSet<Complaint> Complaints { get; set; }

////////    public virtual DbSet<ComplaintStatusHistory> ComplaintStatusHistories { get; set; }

////////    public virtual DbSet<Feedback> Feedbacks { get; set; }

////////    public virtual DbSet<LtRoom> LtRooms { get; set; }

////////    public virtual DbSet<LtRoomBooking> LtRoomBookings { get; set; }

////////    public virtual DbSet<LtRoomSchedule> LtRoomSchedules { get; set; }

////////    public virtual DbSet<Payment> Payments { get; set; }

////////    public virtual DbSet<ProgrammingLanguage> ProgrammingLanguages { get; set; }

////////    public virtual DbSet<Request> Requests { get; set; }

////////    public virtual DbSet<RequestCoursePlan> RequestCoursePlans { get; set; }

////////    public virtual DbSet<RequestGroup> RequestGroups { get; set; }

////////    public virtual DbSet<Schedule> Schedules { get; set; }

////////    public virtual DbSet<Student> Students { get; set; }

////////    public virtual DbSet<StudentCourse> StudentCourses { get; set; }

////////    public virtual DbSet<StudentCourseContent> StudentCourseContents { get; set; }

////////    public virtual DbSet<StudentCourseFee> StudentCourseFees { get; set; }

////////    public virtual DbSet<StudentFriend> StudentFriends { get; set; }

////////    public virtual DbSet<StudentSchedule> StudentSchedules { get; set; }

////////    public virtual DbSet<StudyGroup> StudyGroups { get; set; }

////////    public virtual DbSet<StudyGroupInvitation> StudyGroupInvitations { get; set; }

////////    public virtual DbSet<StudyGroupMember> StudyGroupMembers { get; set; }

////////    public virtual DbSet<Tutor> Tutors { get; set; }

////////    public virtual DbSet<TutorCourse> TutorCourses { get; set; }

////////    public virtual DbSet<TutorCourseEvidence> TutorCourseEvidences { get; set; }

////////    public virtual DbSet<TutorCourseRate> TutorCourseRates { get; set; }

////////    public virtual DbSet<TutorPreviousTeacher> TutorPreviousTeachers { get; set; }

////////    public virtual DbSet<TutorCourseProgrammingLanguage> TutorCourseProgrammingLanguages { get; set; }

////////    public virtual DbSet<AccountRestoreRequest> AccountRestoreRequests { get; set; } = null!;
////////    public DbSet<RequestSlot> RequestSlots { get; set; }

////////    public virtual DbSet<ClassReminder> ClassReminders { get; set; } = null!;

////////    public virtual DbSet<Notification> Notifications { get; set; }

////////    public virtual DbSet<ParentStudent> ParentStudents { get; set; }

////////    public virtual DbSet<TutorPaymentAccount> TutorPaymentAccounts { get; set; }

////////    public virtual DbSet<User> Users { get; set; }

////////    protected override void OnConfiguring(DbContextOptionsBuilder optionsBuilder) { }

////////    protected override void OnModelCreating(ModelBuilder modelBuilder)
////////    {
////////        //modelBuilder.Entity<Course>(entity =>
////////        //{
////////        //    entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AEB9F1622F");

////////        //    entity.ToTable("Course");

////////        //    entity.Property(e => e.CourseId).HasColumnName("course_id");
////////        //    entity.Property(e => e.AdminSetMaxHourlyRate)
////////        //        .HasColumnType("decimal(10, 2)")
////////        //        .HasColumnName("admin_set_max_hourly_rate");
////////        //    entity.Property(e => e.AdminSetMinHourlyRate)
////////        //        .HasColumnType("decimal(10, 2)")
////////        //        .HasColumnName("admin_set_min_hourly_rate");
////////        //    entity.Property(e => e.CourseTitle)
////////        //        .HasMaxLength(100)
////////        //        .IsUnicode(false)
////////        //        .HasColumnName("course_title");
////////        //    entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
////////        //    entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
////////        //    entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
////////        //    entity.Property(e => e.TotalStandardClasses)
////////        //        .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
////////        //        .HasColumnName("total_standard_classes");
////////        //});


////////        modelBuilder.Entity<Course>(entity =>
////////        {
////////            entity.HasKey(e => e.CourseId).HasName("PK__Course__8F1EF7AE155F5DF4");

////////            entity.ToTable("Course");

////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.AdminSetMaxHourlyRate)
////////                .HasColumnType("decimal(10, 2)")
////////                .HasColumnName("admin_set_max_hourly_rate");
////////            entity.Property(e => e.AdminSetMinHourlyRate)
////////                .HasColumnType("decimal(10, 2)")
////////                .HasColumnName("admin_set_min_hourly_rate");
////////            entity.Property(e => e.CourseTitle)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("course_title");
////////            entity.Property(e => e.HasLabComponent).HasColumnName("has_lab_component");
////////            entity.Property(e => e.IsProgramming).HasColumnName("is_programming");
////////            entity.Property(e => e.ProgrammingLanguage)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("programming_language");
////////            entity.Property(e => e.StandardClassesPerWeek).HasColumnName("standard_classes_per_week");
////////            entity.Property(e => e.StandardDurationWeeks).HasColumnName("standard_duration_weeks");
////////            entity.Property(e => e.TotalStandardClasses)
////////                .HasComputedColumnSql("([standard_duration_weeks]*[standard_classes_per_week])", true)
////////                .HasColumnName("total_standard_classes");
////////        });

////////        modelBuilder.Entity<CourseCode>(entity =>
////////        {
////////            entity.HasKey(e => e.CourseCodeId).HasName("PK__Course_C__ED853DAC522565D9");

////////            entity.ToTable("Course_Code");

////////            entity.HasIndex(e => e.CourseCode1, "IX_CourseCode_Code");

////////            entity.HasIndex(e => new { e.Institute, e.CourseCode1, e.Program }, "UQ_Course_Code").IsUnique();

////////            entity.Property(e => e.CourseCodeId).HasColumnName("course_code_id");
////////            entity.Property(e => e.CourseCode1)
////////                .HasMaxLength(50)
////////                .IsUnicode(false)
////////                .HasColumnName("course_code");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.Description)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("description");
////////            entity.Property(e => e.Institute)
////////                .HasMaxLength(150)
////////                .IsUnicode(false)
////////                .HasColumnName("institute");
////////            entity.Property(e => e.Program)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("program");

////////            entity.HasOne(d => d.Course).WithMany(p => p.CourseCodes)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Course_Co__cours__3DE82FB7");
////////        });

////////        modelBuilder.Entity<CoursePlanSession>(entity =>
////////        {
////////            entity.HasKey(e => e.SessionId).HasName("PK__Course_P__69B13FDCE707B46D");

////////            entity.ToTable("Course_Plan_Session");

////////            entity.HasIndex(e => new { e.PlanId, e.ClassNumber }, "UQ__Course_P__35AC26BE9344BB0B").IsUnique();

////////            entity.Property(e => e.SessionId).HasColumnName("session_id");
////////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
////////            entity.Property(e => e.ClassNumber).HasColumnName("class_number");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.EndTime).HasColumnName("end_time");
////////            entity.Property(e => e.PlanId).HasColumnName("plan_id");
////////            entity.Property(e => e.StartTime).HasColumnName("start_time");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Scheduled")
////////                .HasColumnName("status");
////////            entity.Property(e => e.WeekNumber).HasColumnName("week_number");

////////            entity.HasOne(d => d.Plan).WithMany(p => p.CoursePlanSessions)
////////                .HasForeignKey(d => d.PlanId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Course_Pl__plan___51EF2864");
////////        });

////////        modelBuilder.Entity<Feedback>(entity =>
////////        {
////////            entity.HasKey(e => e.FeedbackId).HasName("PK__Feedback__7A6B2B8C35A2CDED");

////////            entity.ToTable("Feedback");

////////            entity.Property(e => e.FeedbackId).HasColumnName("feedback_id");
////////            entity.Property(e => e.Comment)
////////                .HasMaxLength(255)
////////                .IsUnicode(false)
////////                .HasColumnName("comment");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.FeedbackBy)
////////                .HasMaxLength(20)
////////                .HasColumnName("feedback_by");
////////            entity.Property(e => e.FeedbackDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("feedback_date");
////////            entity.Property(e => e.Rating).HasColumnName("rating");
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////////            entity.HasOne(d => d.Course).WithMany(p => p.Feedbacks)
////////                .HasForeignKey(d => d.CourseId)
////////                .HasConstraintName("FK__Feedback__course__66603565");

////////            entity.HasOne(d => d.Student).WithMany(p => p.Feedbacks)
////////                .HasForeignKey(d => d.StudentId)
////////                .HasConstraintName("FK__Feedback__studen__6477ECF3");

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.Feedbacks)
////////                .HasForeignKey(d => d.TutorId)
////////                .HasConstraintName("FK__Feedback__tutor___656C112C");
////////        });

////////        modelBuilder.Entity<LtRoom>(entity =>
////////        {
////////            entity.HasKey(e => e.LtRoomId).HasName("PK__LT_Room__C7493DA17983D96F");

////////            entity.ToTable("LT_Room");

////////            entity.HasIndex(e => e.RoomName, "UQ__LT_Room__1B7D99CD7085811F").IsUnique();

////////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
////////            entity.Property(e => e.Capacity)
////////                .HasDefaultValue(3)
////////                .HasColumnName("capacity");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.RoomName)
////////                .HasMaxLength(50)
////////                .IsUnicode(false)
////////                .HasColumnName("room_name");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Active")
////////                .HasColumnName("status");
////////        });

////////        modelBuilder.Entity<LtRoomBooking>(entity =>
////////        {
////////            entity.HasKey(e => e.LtBookingId).HasName("PK__LT_Room___4ECCAA7FB90BA073");

////////            entity.ToTable("LT_Room_Booking");

////////            entity.Property(e => e.LtBookingId).HasColumnName("lt_booking_id");
////////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.Day)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("day");
////////            entity.Property(e => e.EndTime).HasColumnName("end_time");
////////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
////////            entity.Property(e => e.StartTime).HasColumnName("start_time");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Booked")
////////                .HasColumnName("status");
////////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////////            entity.HasOne(d => d.Course).WithMany(p => p.LtRoomBookings)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__LT_Room_B__cours__0C50D423");

////////            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomBookings)
////////                .HasForeignKey(d => d.LtRoomId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__LT_Room_B__lt_ro__0A688BB1");

////////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.LtRoomBookings)
////////                .HasForeignKey(d => d.StudyGroupId)
////////                .HasConstraintName("FK__LT_Room_B__study__0D44F85C");

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.LtRoomBookings)
////////                .HasForeignKey(d => d.TutorId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__LT_Room_B__tutor__0B5CAFEA");
////////        });

////////        modelBuilder.Entity<LtRoomSchedule>(entity =>
////////        {
////////            entity.HasKey(e => e.LtScheduleId).HasName("PK__LT_Room___6866EEFA2BF64480");

////////            entity.ToTable("LT_Room_Schedule");

////////            entity.Property(e => e.LtScheduleId).HasColumnName("lt_schedule_id");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.Day)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("day");
////////            entity.Property(e => e.EndDate).HasColumnName("end_date");
////////            entity.Property(e => e.LtRoomId).HasColumnName("lt_room_id");
////////            entity.Property(e => e.StartDate).HasColumnName("start_date");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Available")
////////                .HasColumnName("status");
////////            entity.Property(e => e.Time)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("time");

////////            entity.HasOne(d => d.LtRoom).WithMany(p => p.LtRoomSchedules)
////////                .HasForeignKey(d => d.LtRoomId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__LT_Room_S__lt_ro__6BE40491");
////////        });

////////        //modelBuilder.Entity<Payment>(entity =>
////////        //{
////////        //    entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

////////        //    entity.ToTable("Payment");

////////        //    entity.Property(e => e.PaymentId).HasColumnName("payment_id");
////////        //    entity.Property(e => e.Amount)
////////        //        .HasColumnType("decimal(10, 2)")
////////        //        .HasColumnName("amount");
////////        //    entity.Property(e => e.FeeId).HasColumnName("fee_id");
////////        //    entity.Property(e => e.ParentStatus)
////////        //        .HasMaxLength(20)
////////        //        .IsUnicode(false)
////////        //        .HasColumnName("parent_status");
////////        //    entity.Property(e => e.PaymentDate)
////////        //        .HasDefaultValueSql("(getdate())")
////////        //        .HasColumnType("datetime")
////////        //        .HasColumnName("payment_date");
////////        //    entity.Property(e => e.PaymentType)
////////        //        .HasMaxLength(20)
////////        //        .IsUnicode(false)
////////        //        .HasColumnName("payment_type");
////////        //    entity.Property(e => e.Remarks)
////////        //        .HasMaxLength(200)
////////        //        .IsUnicode(false)
////////        //        .HasColumnName("remarks");
////////        //    entity.Property(e => e.TutorStatus)
////////        //        .HasMaxLength(20)
////////        //        .IsUnicode(false)
////////        //        .HasColumnName("tutor_status");

////////        //    entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
////////        //        .HasForeignKey(d => d.FeeId)
////////        //        .HasConstraintName("FK__Payment__fee_id__2645B050");
////////        //});
////////        modelBuilder.Entity<TutorPaymentAccount>(entity =>
////////        {
////////            entity.ToTable("Tutor_Payment_Account");

////////            entity.HasKey(e => e.AccountId);

////////            entity.Property(e => e.AccountId).HasColumnName("account_id");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////////            entity.Property(e => e.BankName)
////////                .HasMaxLength(100).IsUnicode(false)
////////                .HasColumnName("bank_name");

////////            entity.Property(e => e.AccountHolderName)
////////                .HasMaxLength(150).IsUnicode(false)
////////                .HasColumnName("account_holder_name");

////////            entity.Property(e => e.AccountNumber)
////////                .HasMaxLength(50).IsUnicode(false)
////////                .HasColumnName("account_number");

////////            entity.Property(e => e.AccountType)
////////                .HasMaxLength(20).IsUnicode(false)
////////                .HasColumnName("account_type");

////////            entity.Property(e => e.IsActive).HasColumnName("is_active");
////////            entity.Property(e => e.CreatedAt).HasColumnName("created_at");
////////            entity.Property(e => e.UpdatedAt).HasColumnName("updated_at");

////////            entity.HasOne(e => e.Tutor)
////////                .WithMany()
////////                .HasForeignKey(e => e.TutorId)
////////                .OnDelete(DeleteBehavior.Restrict);
////////        });

////////        modelBuilder.Entity<ParentStudent>(entity =>
////////        {
////////            entity.ToTable("Parent_Student");

////////            entity.HasKey(e => e.ParentStudentId);

////////            entity.Property(e => e.ParentStudentId)
////////                .HasColumnName("parent_student_id");

////////            entity.Property(e => e.ParentUserId)
////////                .HasColumnName("parent_user_id");

////////            entity.Property(e => e.StudentId)
////////                .HasColumnName("student_id");

////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("status");

////////            entity.Property(e => e.CreatedAt)
////////                .HasColumnName("created_at");

////////            entity.HasIndex(e => new { e.ParentUserId, e.StudentId })
////////                .IsUnique();
////////        });

////////        modelBuilder.Entity<Payment>(entity =>
////////        {
////////            entity.HasKey(e => e.PaymentId).HasName("PK__Payment__ED1FC9EA8811CF21");

////////            entity.ToTable("Payment");

////////            entity.Property(e => e.PaymentId).HasColumnName("payment_id");
////////            entity.Property(e => e.Amount)
////////                .HasColumnType("decimal(10, 2)")
////////                .HasColumnName("amount");
////////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
////////            entity.Property(e => e.ParentStatus)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("parent_status");
////////            entity.Property(e => e.PaymentDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("payment_date");
////////            entity.Property(e => e.PaymentType)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("payment_type");
////////            entity.Property(e => e.Remarks)
////////                .HasMaxLength(200)
////////                .IsUnicode(false)
////////                .HasColumnName("remarks");
////////            entity.Property(e => e.TutorStatus)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("tutor_status");

////////            entity.HasOne(d => d.Fee).WithMany(p => p.Payments)
////////                .HasForeignKey(d => d.FeeId)
////////                .HasConstraintName("FK__Payment__fee_id__2645B050");
////////            entity.Property(e => e.SubmittedByUserId)
////////        .HasColumnName("submitted_by_user_id");

////////            entity.Property(e => e.TransactionReference)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("transaction_reference");

////////            entity.Property(e => e.PaymentProofPath)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("payment_proof_path");

////////            entity.Property(e => e.PaymentStatus)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("payment_status")
////////                .HasDefaultValue("Pending");

////////            entity.Property(e => e.RejectionReason)
////////                .HasMaxLength(500)
////////                .HasColumnName("rejection_reason");

////////            entity.Property(e => e.ReviewedAt)
////////                .HasColumnName("reviewed_at")
////////                .HasColumnType("datetime2(0)");

////////            entity.Property(e => e.ReviewedByTutorId)
////////                .HasColumnName("reviewed_by_tutor_id");

////////            entity.Property(e => e.AccountId)
////////                .HasColumnName("account_id");

////////            entity.Property(e => e.PaidToBankName)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("paid_to_bank_name");

////////            entity.Property(e => e.PaidToAccountHolder)
////////                .HasMaxLength(150)
////////                .IsUnicode(false)
////////                .HasColumnName("paid_to_account_holder");

////////            entity.Property(e => e.PaidToAccountNumber)
////////                .HasMaxLength(50)
////////                .IsUnicode(false)
////////                .HasColumnName("paid_to_account_number");

////////            entity.HasOne<TutorPaymentAccount>()
////////                .WithMany()
////////                .HasForeignKey(e => e.AccountId)
////////                .OnDelete(DeleteBehavior.Restrict);

////////            entity.HasOne<User>()
////////                .WithMany()
////////                .HasForeignKey(e => e.SubmittedByUserId)
////////                .OnDelete(DeleteBehavior.Restrict);

////////            entity.HasOne<Tutor>()
////////                .WithMany()
////////                .HasForeignKey(e => e.ReviewedByTutorId)
////////                .OnDelete(DeleteBehavior.Restrict);

////////        });

////////        modelBuilder.Entity<ProgrammingLanguage>(entity =>
////////        {
////////            entity.HasKey(e => e.LanguageId).HasName("PK__Programm__804CF6B324CAF069");

////////            entity.ToTable("Programming_Language");

////////            entity.HasIndex(e => e.LanguageName, "UQ__Programm__9CE823832DBD0393").IsUnique();

////////            entity.Property(e => e.LanguageId).HasColumnName("language_id");
////////            entity.Property(e => e.LanguageName)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("language_name");
////////            entity.Property(e => e.Status)
////////                .HasDefaultValue(true)
////////                .HasColumnName("status");
////////        });

////////        modelBuilder.Entity<Request>(entity =>
////////        {
////////            entity.HasKey(e => e.RequestId).HasName("PK__Request__18D3B90F519F4A7A");

////////            entity.ToTable("Request");

////////            entity.Property(e => e.RequestId).HasColumnName("request_id");
////////            entity.Property(e => e.ClassDate).HasColumnName("class_date");
////////            entity.Property(e => e.OriginalClassDate).HasColumnName("original_class_date");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.Day)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("day");
////////            entity.Property(e => e.LearningDuration).HasColumnName("learning_duration");
////////            entity.Property(e => e.LearningDurationUnit)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("learning_duration_unit");
////////            entity.Property(e => e.LearningMode)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("learning_mode");
////////            entity.Property(e => e.ParentRequestId).HasColumnName("parent_request_id");
////////            entity.Property(e => e.RequestDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("request_date");
////////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
////////            entity.Property(e => e.RequestType)
////////                .HasMaxLength(50)
////////                .IsUnicode(false)
////////                .HasColumnName("request_type");
////////            entity.Property(e => e.ResponseDeadline)
////////                .HasColumnType("datetime")
////////                .HasColumnName("response_deadline");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(50)
////////                .IsUnicode(false);
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
////////            entity.Property(e => e.Time)
////////                .HasMaxLength(100)
////////                .IsUnicode(false);
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////////            entity.Property(e => e.TutorSequence).HasColumnName("tutor_sequence");

////////            entity.HasOne(d => d.Course).WithMany(p => p.Requests)
////////                .HasForeignKey(d => d.CourseId)
////////                .HasConstraintName("FK__Request__course___5FB337D6");

////////            entity.HasOne(d => d.RequestGroup).WithMany(p => p.Requests)
////////                .HasForeignKey(d => d.RequestGroupId)
////////                .HasConstraintName("FK_Request_RequestGroup");

////////            entity.HasOne(d => d.Student).WithMany(p => p.Requests)
////////                .HasForeignKey(d => d.StudentId)
////////                .HasConstraintName("FK__Request__student__5DCAEF64");

////////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.Requests)
////////                .HasForeignKey(d => d.StudyGroupId)
////////                .HasConstraintName("FK_Request_Study_Group");

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.Requests)
////////                .HasForeignKey(d => d.TutorId)
////////                .HasConstraintName("FK__Request__tutor_i__5EBF139D");
////////        });

////////        modelBuilder.Entity<RequestCoursePlan>(entity =>
////////        {
////////            entity.HasKey(e => e.PlanId).HasName("PK__Request___BE9F8F1D949AF30C");

////////            entity.ToTable("Request_Course_Plan");

////////            entity.HasIndex(e => e.RequestGroupId, "UQ__Request___30D47C28D307C790").IsUnique();

////////            entity.Property(e => e.PlanId).HasColumnName("plan_id");
////////            entity.Property(e => e.ApprovedByTutorId).HasColumnName("approved_by_tutor_id");
////////            entity.Property(e => e.ApprovedDate)
////////                .HasColumnType("datetime")
////////                .HasColumnName("approved_date");
////////            entity.Property(e => e.ClassDurationMinutes).HasColumnName("class_duration_minutes");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.OriginalClassesPerWeek).HasColumnName("original_classes_per_week");
////////            entity.Property(e => e.OriginalDurationWeeks).HasColumnName("original_duration_weeks");
////////            entity.Property(e => e.PlanType)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("plan_type");
////////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
////////            entity.Property(e => e.RequestedClassesPerWeek).HasColumnName("requested_classes_per_week");
////////            entity.Property(e => e.RequestedDurationWeeks).HasColumnName("requested_duration_weeks");
////////            entity.Property(e => e.StartDate).HasColumnName("start_date");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Pending")
////////                .HasColumnName("status");
////////            entity.Property(e => e.TargetEndDate).HasColumnName("target_end_date");
////////            entity.Property(e => e.TotalClasses).HasColumnName("total_classes");
////////            entity.Property(e => e.TutorRemarks)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("tutor_remarks");

////////            entity.HasOne(d => d.ApprovedByTutor).WithMany(p => p.RequestCoursePlans)
////////                .HasForeignKey(d => d.ApprovedByTutorId)
////////                .HasConstraintName("FK_RequestCoursePlan_Tutor");

////////            entity.HasOne(d => d.RequestGroup).WithOne(p => p.RequestCoursePlan)
////////                .HasForeignKey<RequestCoursePlan>(d => d.RequestGroupId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Request_C__reque__43A1090D");
////////        });

////////        modelBuilder.Entity<RequestGroup>(entity =>
////////        {
////////            entity.HasKey(e => e.RequestGroupId).HasName("PK__Request___30D47C2981974292");

////////            entity.ToTable("Request_Group");

////////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.CurrentRequestId).HasColumnName("current_request_id");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(30)
////////                .IsUnicode(false)
////////                .HasColumnName("status");
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");

////////            entity.HasOne(d => d.Course).WithMany(p => p.RequestGroups)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Request_G__cours__51300E55");

////////            entity.HasOne(d => d.Student).WithMany(p => p.RequestGroups)
////////                .HasForeignKey(d => d.StudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Request_G__stude__503BEA1C");
////////        });

////////        modelBuilder.Entity<Schedule>(entity =>
////////        {
////////            entity.HasKey(e => e.ScheduleId).HasName("PK__Schedule__C46A8A6FEF990444");

////////            entity.ToTable("Schedule");

////////            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
////////            entity.Property(e => e.Day)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("day");
////////            entity.Property(e => e.EndDate).HasColumnName("end_date");
////////            entity.Property(e => e.StartDate).HasColumnName("start_date");
////////            entity.Property(e => e.Time)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("time");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////////            entity.Property(e => e.Type)
////////                .HasMaxLength(50)
////////                .IsUnicode(false);

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.Schedules)
////////                .HasForeignKey(d => d.TutorId)
////////                .HasConstraintName("FK__Schedule__tutor___5629CD9C");
////////        });

////////        modelBuilder.Entity<Student>(entity =>
////////        {
////////            entity.HasKey(e => e.StudentId).HasName("PK__Student__2A33069A6C1D77D6");

////////            entity.ToTable("Student");

////////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////////            entity.Property(e => e.FatherCnic)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("Father_Cnic");
////////            entity.Property(e => e.FeeResponsibility)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("fee_responsibility");
////////            entity.Property(e => e.Location)
////////                .IsUnicode(false)
////////                .HasColumnName("location");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("status");
////////            entity.Property(e => e.UserId).HasColumnName("user_id");

////////            entity.HasOne(d => d.User).WithMany(p => p.Students)
////////                .HasForeignKey(d => d.UserId)
////////                .HasConstraintName("FK__Student__user_id__5165187F");
////////        });

////////        modelBuilder.Entity<StudentCourse>(entity =>
////////        {
////////            entity.HasKey(e => new { e.StudentId, e.CourseId })
////////                .HasName("PK__Student___D2C2E9E09DC4D622");

////////            entity.ToTable("Student_Course");

////////            entity.Property(e => e.StudentId)
////////                .HasColumnName("student_id");

////////            entity.Property(e => e.CourseId)
////////                .HasColumnName("course_id");

////////            entity.Property(e => e.Grade)
////////                .HasMaxLength(10)
////////                .IsUnicode(false)
////////                .HasColumnName("grade");

////////            entity.Property(e => e.PreferredLanguageId)
////////                .HasColumnName("preferred_language_id");

////////            // =========================================
////////            // STUDENT COURSE ENROLLMENT PLAN COLUMNS
////////            // =========================================

////////            entity.Property(e => e.SelectedPlanType)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("selected_plan_type");

////////            entity.Property(e => e.SelectedDurationWeeks)
////////                .HasColumnName("selected_duration_weeks");

////////            entity.Property(e => e.SelectedClassesPerWeek)
////////                .HasColumnName("selected_classes_per_week");

////////            entity.Property(e => e.SelectedTotalClasses)
////////                .HasColumnName("selected_total_classes");

////////            // =========================================
////////            // RELATIONSHIPS
////////            // =========================================

////////            entity.HasOne(d => d.Course)
////////                .WithMany(p => p.StudentCourses)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Student_C__cours__72C60C4A");

////////            entity.HasOne(d => d.PreferredLanguage)
////////                .WithMany(p => p.StudentCourses)
////////                .HasForeignKey(d => d.PreferredLanguageId)
////////                .HasConstraintName("FK_StudentCourse_Language");
////////        });

////////        modelBuilder.Entity<StudentCourseContent>(entity =>
////////        {
////////            entity.HasKey(e => e.ContentId).HasName("PK__Student___655FE5105D0E97CF");

////////            entity.ToTable("Student_Course_Content");

////////            entity.Property(e => e.ContentId).HasColumnName("content_id");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.Description)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("description");
////////            entity.Property(e => e.FileName)
////////                .HasMaxLength(255)
////////                .IsUnicode(false)
////////                .HasColumnName("file_name");
////////            entity.Property(e => e.FilePath)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("file_path");
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////////            entity.Property(e => e.Title)
////////                .HasMaxLength(150)
////////                .IsUnicode(false)
////////                .HasColumnName("title");
////////            entity.Property(e => e.UploadedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("uploaded_date");

////////            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseContents)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Student_C__cours__56E8E7AB");

////////            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseContents)
////////                .HasForeignKey(d => d.StudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Student_C__stude__55F4C372");
////////        });

////////        modelBuilder.Entity<StudentCourseFee>(entity =>
////////        {
////////            entity.HasKey(e => e.FeeId).HasName("PK__Student___A19C8AFB7090B923");

////////            entity.ToTable("Student_Course_Fee");

////////            entity.HasIndex(e => new { e.StudentId, e.TutorId, e.CourseId }, "UQ__Student___80B1FDBC799B4612").IsUnique();

////////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.FeeResponsibility)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Parent")
////////                .HasColumnName("fee_responsibility");
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////////            entity.Property(e => e.TotalFee)
////////                .HasColumnType("decimal(10, 2)")
////////                .HasColumnName("total_fee");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////////            entity.HasOne(d => d.Course).WithMany(p => p.StudentCourseFees)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Student_C__cours__22751F6C");

////////            entity.HasOne(d => d.Student).WithMany(p => p.StudentCourseFees)
////////                .HasForeignKey(d => d.StudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Student_C__stude__208CD6FA");

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.StudentCourseFees)
////////                .HasForeignKey(d => d.TutorId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Student_C__tutor__2180FB33");
////////        });

////////        modelBuilder.Entity<StudentFriend>(entity =>
////////        {
////////            entity.HasKey(e => e.FriendshipId).HasName("PK__Student___BC802BCFF5EB167E");

////////            entity.ToTable("Student_Friend");

////////            entity.Property(e => e.FriendshipId).HasColumnName("friendship_id");
////////            entity.Property(e => e.AcceptedDate)
////////                .HasColumnType("datetime")
////////                .HasColumnName("accepted_date");
////////            entity.Property(e => e.FriendStudentId).HasColumnName("friend_student_id");
////////            entity.Property(e => e.RequestedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("requested_date");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Pending")
////////                .HasColumnName("status");
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");

////////            entity.HasOne(d => d.FriendStudent).WithMany(p => p.StudentFriendFriendStudents)
////////                .HasForeignKey(d => d.FriendStudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Student_F__frien__72910220");

////////            entity.HasOne(d => d.Student).WithMany(p => p.StudentFriendStudents)
////////                .HasForeignKey(d => d.StudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Student_F__stude__719CDDE7");
////////        });

////////        modelBuilder.Entity<StudentSchedule>(entity =>
////////        {
////////            entity.HasKey(e => e.ScheduleId).HasName("PK__Student___C46A8A6FA77E8ECE");

////////            entity.ToTable("Student_Schedule");

////////            entity.Property(e => e.ScheduleId).HasColumnName("schedule_id");
////////            entity.Property(e => e.Day)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("day");
////////            entity.Property(e => e.EndDate).HasColumnName("end_date");
////////            entity.Property(e => e.StartDate).HasColumnName("start_date");
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////////            entity.Property(e => e.Time)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("time");
////////            entity.Property(e => e.Type)
////////                .HasMaxLength(50)
////////                .IsUnicode(false);

////////            entity.HasOne(d => d.Student).WithMany(p => p.StudentSchedules)
////////                .HasForeignKey(d => d.StudentId)
////////                .HasConstraintName("FK__Student_S__stude__6D0D32F4");
////////        });

////////        modelBuilder.Entity<StudyGroup>(entity =>
////////        {
////////            entity.HasKey(e => e.StudyGroupId).HasName("PK__Study_Gr__2471BA04515DEE7C");

////////            entity.ToTable("Study_Group");

////////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.CreatedByStudentId).HasColumnName("created_by_student_id");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.GroupName)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("group_name");
////////            entity.Property(e => e.MaxStudents)
////////                .HasDefaultValue(10)
////////                .HasColumnName("max_students");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Open")
////////                .HasColumnName("status");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////////            entity.HasOne(d => d.Course).WithMany(p => p.StudyGroups)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Study_Gro__cours__7B264821");

////////            entity.HasOne(d => d.CreatedByStudent).WithMany(p => p.StudyGroups)
////////                .HasForeignKey(d => d.CreatedByStudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Study_Gro__creat__7A3223E8");

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.StudyGroups)
////////                .HasForeignKey(d => d.TutorId)
////////                .HasConstraintName("FK__Study_Gro__tutor__7C1A6C5A");
////////        });

////////        modelBuilder.Entity<StudyGroupInvitation>(entity =>
////////        {
////////            entity.HasKey(e => e.InvitationId).HasName("PK__Study_Gr__94B74D7CA40D19B2");

////////            entity.ToTable("Study_Group_Invitation");

////////            entity.Property(e => e.InvitationId).HasColumnName("invitation_id");
////////            entity.Property(e => e.InvitationDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("invitation_date");
////////            entity.Property(e => e.InvitedByStudentId).HasColumnName("invited_by_student_id");
////////            entity.Property(e => e.InvitedStudentId).HasColumnName("invited_student_id");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Pending")
////////                .HasColumnName("status");
////////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

////////            entity.HasOne(d => d.InvitedByStudent).WithMany(p => p.StudyGroupInvitationInvitedByStudents)
////////                .HasForeignKey(d => d.InvitedByStudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Study_Gro__invit__2057CCD0");

////////            entity.HasOne(d => d.InvitedStudent).WithMany(p => p.StudyGroupInvitationInvitedStudents)
////////                .HasForeignKey(d => d.InvitedStudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Study_Gro__invit__1F63A897");

////////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupInvitations)
////////                .HasForeignKey(d => d.StudyGroupId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Study_Gro__study__1E6F845E");
////////        });

////////        modelBuilder.Entity<StudyGroupMember>(entity =>
////////        {
////////            entity.HasKey(e => e.GroupMemberId).HasName("PK__Study_Gr__F3C66B8C02A9B3E4");

////////            entity.ToTable("Study_Group_Member");

////////            entity.HasIndex(e => new { e.StudyGroupId, e.StudentId }, "UQ__Study_Gr__96D28A6CDBC8BD28").IsUnique();

////////            entity.Property(e => e.GroupMemberId).HasColumnName("group_member_id");
////////            entity.Property(e => e.JoinedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("joined_date");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Active")
////////                .HasColumnName("status");
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////////            entity.Property(e => e.StudyGroupId).HasColumnName("study_group_id");

////////            entity.HasOne(d => d.Student).WithMany(p => p.StudyGroupMembers)
////////                .HasForeignKey(d => d.StudentId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Study_Gro__stude__04AFB25B");

////////            entity.HasOne(d => d.StudyGroup).WithMany(p => p.StudyGroupMembers)
////////                .HasForeignKey(d => d.StudyGroupId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Study_Gro__study__03BB8E22");
////////        });

////////        modelBuilder.Entity<Tutor>(entity =>
////////        {
////////            entity.HasKey(e => e.TutorId).HasName("PK__Tutor__50DE5D0142BF8F72");

////////            entity.ToTable("Tutor");

////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////////            entity.Property(e => e.Experience).HasColumnName("experience");
////////            entity.Property(e => e.Location)
////////                .IsUnicode(false)
////////                .HasColumnName("location");
////////            entity.Property(e => e.Qualification)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("qualification");
////////            entity.Property(e => e.Radius).HasColumnName("radius");
////////            entity.Property(e => e.Status)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("status");
////////            entity.Property(e => e.TeachingMode)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("teaching_mode");
////////            entity.Property(e => e.UserId).HasColumnName("user_id");

////////            entity.HasOne(d => d.User).WithMany(p => p.Tutors)
////////                .HasForeignKey(d => d.UserId)
////////                .HasConstraintName("FK__Tutor__user_id__4E88ABD4");
////////        });

////////        modelBuilder.Entity<TutorCourse>(entity =>
////////        {
////////            entity.HasKey(e => new { e.TutorId, e.CourseId }).HasName("PK__Tutor_Co__A82FB27BA4857372");

////////            entity.ToTable("Tutor_Course");

////////            entity.HasIndex(e => e.GradeVerificationStatus, "IX_TutorCourse_Verification");

////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.CompletedDate)
////////                .HasColumnType("datetime")
////////                .HasColumnName("completed_date");
////////            entity.Property(e => e.Grade)
////////                .HasMaxLength(10)
////////                .IsUnicode(false)
////////                .HasColumnName("grade");
////////            entity.Property(e => e.GradeVerificationStatus)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Pending")
////////                .HasColumnName("grade_verification_status");
////////            entity.Property(e => e.Institute)
////////                .HasMaxLength(150)
////////                .IsUnicode(false)
////////                .HasColumnName("institute");
////////            entity.Property(e => e.IsCompleted).HasColumnName("is_completed");
////////            entity.Property(e => e.LabCompleted).HasColumnName("lab_completed");
////////            entity.Property(e => e.VerificationRemarks)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("verification_remarks");
////////            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
////////            entity.Property(e => e.VerifiedDate)
////////                .HasColumnType("datetime")
////////                .HasColumnName("verified_date");

////////            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourses)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Tutor_Cou__cours__59FA5E80");

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourses)
////////                .HasForeignKey(d => d.TutorId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Tutor_Cou__tutor__59063A47");

////////            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourses)
////////                .HasForeignKey(d => d.VerifiedBy)
////////                .HasConstraintName("FK_TutorCourse_VerifiedBy");
////////        });

////////        modelBuilder.Entity<TutorCourseEvidence>(entity =>
////////        {
////////            entity.HasKey(e => e.EvidenceId).HasName("PK__Tutor_Co__C59A788E1101AD43");

////////            entity.ToTable("Tutor_Course_Evidence");

////////            entity.HasIndex(e => e.VerificationStatus, "IX_CourseEvidence_Status");

////////            entity.Property(e => e.EvidenceId).HasColumnName("evidence_id");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.EvidenceType)
////////                .HasMaxLength(30)
////////                .IsUnicode(false)
////////                .HasColumnName("evidence_type");
////////            entity.Property(e => e.FileName)
////////                .HasMaxLength(255)
////////                .IsUnicode(false)
////////                .HasColumnName("file_name");
////////            entity.Property(e => e.FilePath)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("file_path");
////////            entity.Property(e => e.Remarks)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("remarks");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////////            entity.Property(e => e.UploadedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("uploaded_date");
////////            entity.Property(e => e.VerificationStatus)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Pending")
////////                .HasColumnName("verification_status");
////////            entity.Property(e => e.VerifiedBy).HasColumnName("verified_by");
////////            entity.Property(e => e.VerifiedDate)
////////                .HasColumnType("datetime")
////////                .HasColumnName("verified_date");

////////            entity.HasOne(d => d.VerifiedByNavigation).WithMany(p => p.TutorCourseEvidences)
////////                .HasForeignKey(d => d.VerifiedBy)
////////                .HasConstraintName("FK__Tutor_Cou__verif__2F9A1060");

////////            entity.HasOne(d => d.TutorCourse).WithMany(p => p.TutorCourseEvidences)
////////                .HasForeignKey(d => new { d.TutorId, d.CourseId })
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Tutor_Course_Evi__2EA5EC27");
////////        });

////////        modelBuilder.Entity<TutorCourseRate>(entity =>
////////        {
////////            entity.HasKey(e => e.RateId).HasName("PK__Tutor_Co__75920B42B74529C1");

////////            entity.ToTable("Tutor_Course_Rate");

////////            entity.Property(e => e.RateId).HasColumnName("rate_id");
////////            entity.Property(e => e.AdminSetMaxHourlyRate)
////////                .HasColumnType("decimal(10, 2)")
////////                .HasColumnName("admin_set_max_hourly_rate");
////////            entity.Property(e => e.AdminSetMinHourlyRate)
////////                .HasColumnType("decimal(10, 2)")
////////                .HasColumnName("admin_set_min_hourly_rate");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.HourlyRate)
////////                .HasColumnType("decimal(10, 2)")
////////                .HasColumnName("hourly_rate");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////////            entity.HasOne(d => d.Course).WithMany(p => p.TutorCourseRates)
////////                .HasForeignKey(d => d.CourseId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Tutor_Cou__cours__1BC821DD");

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorCourseRates)
////////                .HasForeignKey(d => d.TutorId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Tutor_Cou__tutor__1AD3FDA4");
////////        });

////////        modelBuilder.Entity<TutorPreviousTeacher>(entity =>
////////        {
////////            entity.HasKey(e => e.PreviousTeacherId).HasName("PK__Tutor_Pr__E6BA194949C9F9DB");

////////            entity.ToTable("Tutor_Previous_Teacher");

////////            entity.HasIndex(e => e.TeacherName, "IX_PreviousTeacher_Name");

////////            entity.Property(e => e.PreviousTeacherId).HasColumnName("previous_teacher_id");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(getdate())")
////////                .HasColumnType("datetime")
////////                .HasColumnName("created_date");
////////            entity.Property(e => e.Description)
////////                .HasMaxLength(500)
////////                .IsUnicode(false)
////////                .HasColumnName("description");
////////            entity.Property(e => e.Institute)
////////                .HasMaxLength(150)
////////                .IsUnicode(false)
////////                .HasColumnName("institute");
////////            entity.Property(e => e.StudyYear).HasColumnName("study_year");
////////            entity.Property(e => e.TeacherName)
////////                .HasMaxLength(150)
////////                .IsUnicode(false)
////////                .HasColumnName("teacher_name");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");

////////            entity.HasOne(d => d.Course).WithMany(p => p.TutorPreviousTeachers)
////////                .HasForeignKey(d => d.CourseId)
////////                .HasConstraintName("FK__Tutor_Pre__cours__29E1370A");

////////            entity.HasOne(d => d.Tutor).WithMany(p => p.TutorPreviousTeachers)
////////                .HasForeignKey(d => d.TutorId)
////////                .OnDelete(DeleteBehavior.ClientSetNull)
////////                .HasConstraintName("FK__Tutor_Pre__tutor__28ED12D1");
////////        });

////////        modelBuilder.Entity<User>(entity =>
////////        {
////////            entity.HasKey(e => e.UserId).HasName("PK__Users__B9BE370FAAD384A7");

////////            entity.HasIndex(e => e.Email, "UQ__Users__AB6E6164B2DCE846").IsUnique();

////////            entity.Property(e => e.UserId).HasColumnName("user_id");
////////            entity.Property(e => e.Cnic)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("cnic");
////////            entity.Property(e => e.Email)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("email");
////////            entity.Property(e => e.FullName)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("full_name");
////////            entity.Property(e => e.Password)
////////                .HasMaxLength(100)
////////                .IsUnicode(false)
////////                .HasColumnName("password");
////////            entity.Property(e => e.Phone)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("phone");
////////            entity.Property(e => e.Role)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("role");

////////            entity.Property(e => e.AccountStatus)
////////               .HasMaxLength(20)
////////               .IsUnicode(false)
////////               .HasDefaultValue("Active")
////////               .HasColumnName("account_status");

////////            entity.Property(e => e.AccountStatusChangedAt)
////////                .HasColumnType("datetime2(0)")
////////                .HasDefaultValueSql("(sysutcdatetime())")
////////                .HasColumnName("account_status_changed_at");
////////        });

////////        modelBuilder.Entity<RequestSlot>(entity =>
////////        {
////////            entity.ToTable("Request_Slot");

////////            entity.HasKey(e => e.RequestSlotId);

////////            entity.Property(e => e.RequestSlotId)
////////                .HasColumnName("request_slot_id");

////////            entity.Property(e => e.RequestId)
////////                .HasColumnName("request_id");

////////            entity.Property(e => e.Day)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("day");

////////            entity.Property(e => e.StartTime)
////////                .HasColumnType("time")
////////                .HasColumnName("start_time");

////////            entity.Property(e => e.EndTime)
////////                .HasColumnType("time")
////////                .HasColumnName("end_time");

////////            entity.Property(e => e.CreatedDate)
////////                .HasDefaultValueSql("(GETDATE())")
////////                .HasColumnName("created_date");

////////            entity.HasOne(e => e.Request)
////////                .WithMany()
////////                .HasForeignKey(e => e.RequestId);
////////        });

////////        modelBuilder.Entity<TutorCourseProgrammingLanguage>(entity =>
////////        {
////////            entity.ToTable("Tutor_Course_Programming_Language");

////////            // Composite Primary Key
////////            entity.HasKey(x => new
////////            {
////////                x.TutorId,
////////                x.CourseId,
////////                x.LanguageId
////////            });

////////            entity.Property(x => x.TutorId)
////////                .HasColumnName("tutor_id");

////////            entity.Property(x => x.CourseId)
////////                .HasColumnName("course_id");

////////            entity.Property(x => x.LanguageId)
////////                .HasColumnName("language_id");

////////            // Relationship with TutorCourse
////////            entity.HasOne(x => x.TutorCourse)
////////                .WithMany()
////////                .HasForeignKey(x => new
////////                {
////////                    x.TutorId,
////////                    x.CourseId
////////                });

////////            // Relationship with ProgrammingLanguage
////////            entity.HasOne(x => x.Language)
////////                .WithMany()
////////                .HasForeignKey(x => x.LanguageId);
////////        });

////////        modelBuilder.Entity<CourseLeaveSettlement>(entity =>
////////        {
////////            entity.ToTable("Course_Leave_Settlement");
////////            entity.HasKey(e => e.SettlementId).HasName("PK_Course_Leave_Settlement");

////////            entity.HasIndex(e => e.RequestGroupId, "UX_CourseLeave_RequestGroup").IsUnique();

////////            entity.Property(e => e.SettlementId)
////////                .ValueGeneratedOnAdd()
////////                .HasColumnName("settlement_id");
////////            entity.Property(e => e.RequestGroupId).HasColumnName("request_group_id");
////////            entity.Property(e => e.FeeId).HasColumnName("fee_id");
////////            entity.Property(e => e.StudentId).HasColumnName("student_id");
////////            entity.Property(e => e.TutorId).HasColumnName("tutor_id");
////////            entity.Property(e => e.CourseId).HasColumnName("course_id");
////////            entity.Property(e => e.InitiatedByUserId).HasColumnName("initiated_by_user_id");
////////            entity.Property(e => e.InitiatedByRole)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasColumnName("initiated_by_role");
////////            entity.Property(e => e.CompletedClassCount).HasColumnName("completed_class_count");
////////            entity.Property(e => e.CompletedHours)
////////                .HasPrecision(10, 2)
////////                .HasColumnName("completed_hours");
////////            entity.Property(e => e.HourlyRate)
////////                .HasPrecision(10, 2)
////////                .HasColumnName("hourly_rate");
////////            entity.Property(e => e.PayableAmount)
////////                .HasPrecision(10, 2)
////////                .HasColumnName("payable_amount");
////////            entity.Property(e => e.CreatedDate)
////////                .HasColumnType("datetime2(0)")
////////                .HasColumnName("created_date");

////////            entity.HasOne<RequestGroup>()
////////                .WithMany()
////////                .HasForeignKey(e => e.RequestGroupId)
////////                .OnDelete(DeleteBehavior.NoAction)
////////                .HasConstraintName("FK_CourseLeave_RequestGroup");
////////            entity.HasOne<StudentCourseFee>()
////////                .WithMany()
////////                .HasForeignKey(e => e.FeeId)
////////                .OnDelete(DeleteBehavior.NoAction)
////////                .HasConstraintName("FK_CourseLeave_Fee");
////////            entity.HasOne<Course>()
////////                .WithMany()
////////                .HasForeignKey(e => e.CourseId)
////////                .OnDelete(DeleteBehavior.NoAction)
////////                .HasConstraintName("FK_CourseLeave_Course");
////////            entity.HasOne<Student>()
////////                .WithMany()
////////                .HasForeignKey(e => e.StudentId)
////////                .OnDelete(DeleteBehavior.NoAction)
////////                .HasConstraintName("FK_CourseLeave_Student");
////////            entity.HasOne<Tutor>()
////////                .WithMany()
////////                .HasForeignKey(e => e.TutorId)
////////                .OnDelete(DeleteBehavior.NoAction)
////////                .HasConstraintName("FK_CourseLeave_Tutor");
////////            entity.HasOne<User>()
////////                .WithMany()
////////                .HasForeignKey(e => e.InitiatedByUserId)
////////                .OnDelete(DeleteBehavior.NoAction)
////////                .HasConstraintName("FK_CourseLeave_User");
////////        });

////////        modelBuilder.Entity<Complaint>(entity =>
////////        {
////////            entity.ToTable("Complaint", table =>
////////            {
////////                table.HasCheckConstraint("CK_Complaint_Status", "[status] IN ('Pending','UnderReview','Resolved','Rejected')");
////////                table.HasCheckConstraint("CK_Complaint_NoSelfComplaint", "[complainant_user_id] <> [accused_user_id]");
////////                table.HasCheckConstraint("CK_Complaint_Reason", "[complaint_reason] IN ('Misbehavior / Misconduct','Unprofessional Behavior','Payment Issues','Attendance Issues','Harassment / Inappropriate Behavior','Violation of Terms and Conditions','Communication Issues','Other')");
////////                table.HasCheckConstraint("CK_Complaint_OtherReason", "([complaint_reason] <> 'Other' AND [other_reason] IS NULL) OR ([complaint_reason] = 'Other' AND [other_reason] IS NOT NULL AND LEN(LTRIM(RTRIM([other_reason]))) > 0)");
////////            });
////////            entity.HasKey(e => e.ComplaintId).HasName("PK_Complaint");
////////            entity.HasIndex(e => new { e.ComplainantUserId, e.CreatedAt }, "IX_Complaint_Complainant_CreatedAt");
////////            entity.HasIndex(e => new { e.Status, e.CreatedAt }, "IX_Complaint_Status_CreatedAt");
////////            entity.HasIndex(e => new { e.AccusedUserId, e.CreatedAt }, "IX_Complaint_Accused_CreatedAt");
////////            entity.HasIndex(e => e.RelatedRequestId, "IX_Complaint_RelatedRequestId");
////////            entity.HasIndex(e => new { e.ComplainantUserId, e.AccusedUserId, e.RelatedRequestId, e.CreatedAt }, "IX_Complaint_DuplicateCheck");

////////            entity.Property(e => e.ComplaintId).ValueGeneratedOnAdd().HasColumnName("complaint_id");
////////            entity.Property(e => e.ComplainantUserId).HasColumnName("complainant_user_id");
////////            entity.Property(e => e.AccusedUserId).HasColumnName("accused_user_id");
////////            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
////////            entity.Property(e => e.ComplaintReason).HasMaxLength(80).IsUnicode(false).HasColumnName("complaint_reason");
////////            entity.Property(e => e.OtherReason).HasMaxLength(200).HasColumnName("other_reason");
////////            entity.Property(e => e.ComplaintDescription).HasMaxLength(4000).HasColumnName("complaint_description");
////////            entity.Property(e => e.Status).HasMaxLength(20).IsUnicode(false).HasDefaultValue("Pending").HasColumnName("status");
////////            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
////////            entity.Property(e => e.ReviewedByUserId).HasColumnName("reviewed_by_user_id");
////////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
////////            entity.Property(e => e.UpdatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("updated_at");
////////            entity.Property(e => e.ResolvedAt).HasColumnType("datetime2(0)").HasColumnName("resolved_at");

////////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ComplainantUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Complainant");
////////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.AccusedUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Accused");
////////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ReviewedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Reviewer");
////////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Complaint_Request");
////////        });

////////        modelBuilder.Entity<ComplaintStatusHistory>(entity =>
////////        {
////////            entity.ToTable("Complaint_Status_History", table =>
////////            {
////////                table.HasCheckConstraint("CK_ComplaintHistory_NewStatus", "[new_status] IN ('Pending','UnderReview','Resolved','Rejected')");
////////                table.HasCheckConstraint("CK_ComplaintHistory_PreviousStatus", "[previous_status] IS NULL OR [previous_status] IN ('Pending','UnderReview','Resolved','Rejected')");
////////                table.HasCheckConstraint("CK_ComplaintHistory_ActorRole", "[changed_by_role] IN ('Student','Tutor','Admin')");
////////            });
////////            entity.HasKey(e => e.ComplaintStatusHistoryId).HasName("PK_Complaint_Status_History");
////////            entity.HasIndex(e => new { e.ComplaintId, e.CreatedAt }, "IX_Complaint_Status_History_Complaint_CreatedAt");
////////            entity.Property(e => e.ComplaintStatusHistoryId).ValueGeneratedOnAdd().HasColumnName("complaint_status_history_id");
////////            entity.Property(e => e.ComplaintId).HasColumnName("complaint_id");
////////            entity.Property(e => e.PreviousStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("previous_status");
////////            entity.Property(e => e.NewStatus).HasMaxLength(20).IsUnicode(false).HasColumnName("new_status");
////////            entity.Property(e => e.AdminResponse).HasMaxLength(4000).HasColumnName("admin_response");
////////            entity.Property(e => e.ChangedByUserId).HasColumnName("changed_by_user_id");
////////            entity.Property(e => e.ChangedByRole).HasMaxLength(20).IsUnicode(false).HasColumnName("changed_by_role");
////////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
////////            entity.HasOne<Complaint>().WithMany().HasForeignKey(e => e.ComplaintId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_Complaint");
////////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.ChangedByUserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_ComplaintHistory_User");
////////        });

////////        modelBuilder.Entity<AccountRestoreRequest>(entity =>
////////        {
////////            entity.ToTable("Account_Restore_Request");

////////            entity.HasKey(e => e.RestoreRequestId)
////////                .HasName("PK_Account_Restore_Request");

////////            entity.HasIndex(e => e.UserId, "UX_RestoreRequest_OnePendingPerUser")
////////                .IsUnique()
////////                .HasFilter("[request_status] = 'Pending'");

////////            entity.Property(e => e.RestoreRequestId)
////////                .HasColumnName("restore_request_id");

////////            entity.Property(e => e.UserId)
////////                .HasColumnName("user_id");

////////            entity.Property(e => e.RequestMessage)
////////                .HasMaxLength(1000)
////////                .HasColumnName("request_message");

////////            entity.Property(e => e.RequestStatus)
////////                .HasMaxLength(20)
////////                .IsUnicode(false)
////////                .HasDefaultValue("Pending")
////////                .HasColumnName("request_status");

////////            entity.Property(e => e.RequestedAt)
////////                .HasColumnType("datetime2(0)")
////////                .HasDefaultValueSql("(sysutcdatetime())")
////////                .HasColumnName("requested_at");

////////            entity.Property(e => e.ReviewedByUserId)
////////                .HasColumnName("reviewed_by_user_id");

////////            entity.Property(e => e.ReviewedAt)
////////                .HasColumnType("datetime2(0)")
////////                .HasColumnName("reviewed_at");

////////            entity.Property(e => e.AdminRemarks)
////////                .HasMaxLength(1000)
////////                .HasColumnName("admin_remarks");

////////            entity.HasOne(e => e.User)
////////                .WithMany(u => u.AccountRestoreRequests)
////////                .HasForeignKey(e => e.UserId)
////////                .OnDelete(DeleteBehavior.NoAction)
////////                .HasConstraintName("FK_RestoreRequest_User");

////////            entity.HasOne(e => e.ReviewedByUser)
////////                .WithMany(u => u.AccountRestoreRequestsReviewed)
////////                .HasForeignKey(e => e.ReviewedByUserId)
////////                .OnDelete(DeleteBehavior.NoAction)
////////                .HasConstraintName("FK_RestoreRequest_Reviewer");
////////        });

////////        modelBuilder.Entity<Notification>(entity =>
////////        {
////////            entity.ToTable("Notification", table =>
////////            {
////////                table.HasCheckConstraint("CK_Notification_Type", "[notification_type] IN ('NewTutorRequest','RequestAccepted','RequestRejected','UpcomingClassReminder','ClassRescheduled','PaymentRecorded','PaymentConfirmed')");
////////                table.HasCheckConstraint("CK_Notification_ReadAt", "([is_read] = 0 AND [read_at] IS NULL) OR ([is_read] = 1 AND [read_at] IS NOT NULL)");
////////            });
////////            entity.HasKey(e => e.NotificationId).HasName("PK_Notification");
////////            entity.HasIndex(e => new { e.UserId, e.DedupeKey }, "UX_Notification_User_Dedupe").IsUnique();
////////            entity.HasIndex(e => new { e.UserId, e.IsRead, e.CreatedAt }, "IX_Notification_User_Read_Created");
////////            entity.HasIndex(e => e.CreatedAt, "IX_Notification_CreatedAt");
////////            entity.Property(e => e.NotificationId).ValueGeneratedOnAdd().HasColumnName("notification_id");
////////            entity.Property(e => e.UserId).HasColumnName("user_id");
////////            entity.Property(e => e.NotificationType).HasMaxLength(40).IsUnicode(false).HasColumnName("notification_type");
////////            entity.Property(e => e.Title).HasMaxLength(160).HasColumnName("title");
////////            entity.Property(e => e.Message).HasMaxLength(1000).HasColumnName("message");
////////            entity.Property(e => e.RelatedRequestId).HasColumnName("related_request_id");
////////            entity.Property(e => e.RelatedPaymentId).HasColumnName("related_payment_id");
////////            entity.Property(e => e.RelatedClassId).HasColumnName("related_class_id");
////////            entity.Property(e => e.IsRead).HasDefaultValue(false).HasColumnName("is_read");
////////            entity.Property(e => e.CreatedAt).HasColumnType("datetime2(0)").HasDefaultValueSql("(sysutcdatetime())").HasColumnName("created_at");
////////            entity.Property(e => e.ReadAt).HasColumnType("datetime2(0)").HasColumnName("read_at");
////////            entity.Property(e => e.DedupeKey).HasMaxLength(200).IsUnicode(false).HasColumnName("dedupe_key");
////////            entity.Property(e => e.ActionRoute).HasMaxLength(80).IsUnicode(false).HasColumnName("action_route");
////////            entity.Property(e => e.ActionId).HasColumnName("action_id");
////////            entity.HasOne<User>().WithMany().HasForeignKey(e => e.UserId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_User");
////////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedRequestId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Request");
////////            entity.HasOne<Payment>().WithMany().HasForeignKey(e => e.RelatedPaymentId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_Payment");
////////            entity.HasOne<Request>().WithMany().HasForeignKey(e => e.RelatedClassId).OnDelete(DeleteBehavior.NoAction).HasConstraintName("FK_Notification_ClassRequest");
////////        });

////////        OnModelCreatingPartial(modelBuilder);
////////    }

////////    partial void OnModelCreatingPartial(ModelBuilder modelBuilder);
////////}