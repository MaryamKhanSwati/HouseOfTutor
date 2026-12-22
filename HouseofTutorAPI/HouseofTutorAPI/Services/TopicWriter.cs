using HouseofTutorAPI.Controllers;
using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Services
{
    public static class TopicWriter
    {
        public static string? Validate(List<TopicInputDto>? topics)
        {
            foreach (var t in topics ?? new())
            {
                if ((t.TopicName?.Trim().Length ?? 0) > 200) return "Topic names can be at most 200 characters.";
                if ((t.Description?.Trim().Length ?? 0) > 500) return "Topic descriptions can be at most 500 characters.";
            }
            return null;
        }

        /// <summary>
        /// Stages new topics for a course (caller saves). Blank names and duplicates are skipped;
        /// a deactivated topic with the same name is reactivated.
        /// </summary>
        public static async Task<int> Add(HouseofTutorContext db, int courseId, List<TopicInputDto>? topics)
        {
            if (topics == null || topics.Count == 0) return 0;

            var existing = await db.CourseTopics.Where(t => t.CourseId == courseId).ToListAsync();
            var byName = existing.ToDictionary(t => t.TopicName.Trim(), StringComparer.OrdinalIgnoreCase);
            int order = existing.Max(t => t.TopicOrder) ?? 0;
            int count = 0;

            foreach (var input in topics)
            {
                string name = input.TopicName?.Trim() ?? "";
                if (name.Length == 0) continue;

                if (byName.TryGetValue(name, out var found))
                {
                    if (found.Status == "Inactive") { found.Status = "Active"; count++; }
                    continue;
                }

                var topic = new CourseTopic
                {
                    CourseId = courseId,
                    TopicName = name,
                    Description = string.IsNullOrWhiteSpace(input.Description) ? null : input.Description.Trim(),
                    TopicOrder = ++order,
                    Status = "Active",
                    CreatedDate = DateTime.Now
                };
                db.CourseTopics.Add(topic);
                byName[name] = topic;
                count++;
            }
            return count;
        }
    }
}