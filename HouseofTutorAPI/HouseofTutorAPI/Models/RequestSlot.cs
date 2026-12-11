using System;
using System.Collections.Generic;

namespace HouseofTutorAPI.Models;

public partial class RequestSlot
{
    public int RequestSlotId { get; set; }

    public int RequestId { get; set; }

    public string Day { get; set; } = null!;

    public TimeOnly StartTime { get; set; }

    public TimeOnly EndTime { get; set; }

    public DateTime? CreatedDate { get; set; }

    public virtual Request Request { get; set; } = null!;
}
