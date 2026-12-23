using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services;

/// <summary>Shared queries: who may be assessed, settings and results.</summary>
public static class AcademicData
{
    public static async Task<AcademicSetting> Settings(this HouseofTutorContext db) =>
        await db.AcademicSettings.AsNoTracking().FirstOrDefaultAsync()
        ?? throw new InvalidOperationException(
            "Academic settings are missing. Run Database/002_Academic_Performance.sql.");

    /// <summary>The logged-in tutor, only if approved. Visiting and Non-Visiting both assess.</summary>
    public static async Task<Tutor?> ActiveTutor(this HouseofTutorContext db, int? userId) =>
        userId == null ? null : await db.Tutors.AsNoTracking()
            .FirstOrDefaultAsync(t => t.UserId == userId && (t.Status == "Approved" || t.Status == "Active"));

    public static async Task<int?> StudentIdOf(this HouseofTutorContext db, int? userId) =>
        userId == null ? null : await db.Students.AsNoTracking()
            .Where(s => s.UserId == userId).Select(s => (int?)s.StudentId).FirstOrDefaultAsync();

    /// <summary>
    /// (course, student) pairs a tutor may assess: an accepted or completed class booking, or an
    /// active membership of the tutor's study group.
    /// </summary>
    public static async Task<List<(int CourseId, int StudentId)>> Teaching(this HouseofTutorContext db, int tutorId)
    {
        var booked = await db.Requests.AsNoTracking()
            .Where(r => r.TutorId == tutorId && r.CourseId != null && r.StudentId != null
                        && (r.Status == "Accepted" || r.Status == "Complete"))
            .Select(r => new { CourseId = r.CourseId!.Value, StudentId = r.StudentId!.Value })
            .Distinct().ToListAsync();
        var grouped = await (
            from g in db.StudyGroups.AsNoTracking()
            join m in db.StudyGroupMembers.AsNoTracking() on g.StudyGroupId equals m.StudyGroupId
            where g.TutorId == tutorId && g.Status != "Cancelled" && m.Status == "Active"
            select new { g.CourseId, m.StudentId }).ToListAsync();
        return booked.Concat(grouped).Select(x => (x.CourseId, x.StudentId)).Distinct().ToList();
    }

    public static async Task<List<int>> EligibleStudents(this HouseofTutorContext db, int tutorId, int courseId,
        int? studyGroupId)
    {
        var ids = (await db.Teaching(tutorId)).Where(x => x.CourseId == courseId)
            .Select(x => x.StudentId).ToList();
        if (studyGroupId == null) return ids;
        var members = await db.StudyGroupMembers.AsNoTracking()
            .Where(m => m.StudyGroupId == studyGroupId && m.Status == "Active")
            .Select(m => m.StudentId).ToListAsync();
        // The group must be this tutor's own group for this course.
        var owns = await db.StudyGroups.AnyAsync(g =>
            g.StudyGroupId == studyGroupId && g.TutorId == tutorId && g.CourseId == courseId);
        return owns ? members : new List<int>();
    }

    /// <summary>
    /// Results for published or closed assessments. Drafts never leave the tutor's own screens,
    /// and an unpublished mark is blanked here so no report can leak it.
    /// </summary>
    public static async Task<List<AcademicResult>> Results(this HouseofTutorContext db,
        ICollection<int>? studentIds = null, int? tutorId = null, int? courseId = null)
    {
        var query = db.AssessmentStudents.AsNoTracking().Where(s => s.Assessment.Status != "Draft");
        if (studentIds != null)
        {
            var ids = studentIds.ToList();
            query = query.Where(s => ids.Contains(s.StudentId));
        }
        if (tutorId != null) query = query.Where(s => s.Assessment.TutorId == tutorId);
        if (courseId != null) query = query.Where(s => s.Assessment.CourseId == courseId);

        var rows = await query.Select(s => new
        {
            s.StudentId,
            s.ObtainedMarks,
            s.IsAbsent,
            s.ResultPublishedAt,
            s.Feedback,
            s.Assessment.AssessmentId,
            s.Assessment.RetakeOfAssessmentId,
            s.Assessment.CourseId,
            s.Assessment.TutorId,
            s.Assessment.AssessmentType,
            s.Assessment.Title,
            s.Assessment.AssessmentDate,
            s.Assessment.TotalMarks,
            s.Assessment.PassingMarks,
            Topics = s.Assessment.Topics.Select(t => t.TopicId).ToList()
        }).ToListAsync();

        return rows.Select(r =>
        {
            var published = r.ResultPublishedAt != null;
            return new AcademicResult(r.AssessmentId, r.RetakeOfAssessmentId ?? r.AssessmentId, r.StudentId,
                r.CourseId, r.TutorId, r.AssessmentType, r.Title, r.AssessmentDate, r.TotalMarks, r.PassingMarks,
                published ? r.ObtainedMarks : null, published && r.IsAbsent, published,
                published ? r.Feedback : null, r.Topics.ToArray());
        }).ToList();
    }

    public static async Task<Dictionary<int, string>> CourseTitles(this HouseofTutorContext db,
        IEnumerable<int> courseIds)
    {
        var ids = courseIds.Distinct().ToList();
        return await db.Courses.AsNoTracking().Where(c => ids.Contains(c.CourseId))
            .ToDictionaryAsync(c => c.CourseId, c => c.CourseTitle ?? "Untitled course");
    }

    public static async Task<Dictionary<int, string>> TutorNames(this HouseofTutorContext db,
        IEnumerable<int> tutorIds)
    {
        var ids = tutorIds.Distinct().ToList();
        return await (from t in db.Tutors.AsNoTracking()
                      join u in db.Users.AsNoTracking() on t.UserId equals u.UserId
                      where ids.Contains(t.TutorId)
                      select new { t.TutorId, u.FullName })
            .ToDictionaryAsync(x => x.TutorId, x => x.FullName ?? "Tutor");
    }
}
