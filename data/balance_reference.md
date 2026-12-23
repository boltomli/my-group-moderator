## Balance Reference

### Starting Stats
| Stat        | Value |
|-------------|-------|
| member_count| 50    |
| morale      | 60    |
| reputation  | 50    |
| activity    | 40    |

### Daily Natural Drift (applied once per day advance)
- Only stats above the baseline of 50 drift down, losing 25% of their excess (minimum -1):
  - morale, reputation, activity: `stat -= max(1, round((stat - 50) * 0.25))`
- Stats at or below 50 do not passively decay.
- member_count does not drift.

### Neglect (Ignore) Penalty
- Unhandled events are settled as "ignore" at day's end (or immediately when clicking 放任):
  - moderation category -> reputation -4
  - drama category -> morale -4
  - growth category -> activity -4

### Event Cadence
- 2-3 actionable events surfaced per day, preferring category variety.
- 55 events total: moderation 16, drama 17, growth 22.

### Event Stat Ranges
- Small impact: ±3–5 points (minor choices, side events)
- Medium impact: ±6–12 points (standard events)
- Large impact: ±13–20 points (critical events, milestones)

### Group Level Thresholds (member-days)
| Level | member-days |
|-------|-------------|
| 2     | 100         |
| 3     | 300         |
| 4     | 600         |
| 5     | 1000        |
| 6     | 1500        |
| 7     | 2100        |
| 8     | 2800        |
| 9     | 3600        |
| 10    | 4500        |
| 11    | 5500        |
| 12    | 6600        |

### Win Condition (30-day run + final grade)
- Survive through day 30; advancing past day 30 completes the run.
- Final score = morale + reputation + activity + min(member_count, 100) (max 400).
- Grades: S >= 350, A >= 300, B >= 250, C >= 190, otherwise D.
- Golden Era achievement still fires once per run when member_count >= 50 and morale/reputation/activity are all >= 90.

### Lose Condition (Disbandment)
- morale = 0 (Group Disbanded) OR member_count = 0 (Group Empty)

### Pacing
- pause: manual only (default)
- normal: 40 seconds per day
- fast: 15 seconds per day
