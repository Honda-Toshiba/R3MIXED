class_name QuestObjective
extends Resource
## One step of a quest, e.g. "Get rid of the zombies in the sewers 0/10".
## Gameplay never touches objectives directly: it reports events to QuestManager
## (QuestManager.report_event(&"killed:enemytype_zombie_goon")), and every shown,
## unfinished objective listening for that event moves forward.

## Unique inside its quest. Used to read or force progress from code.
@export var id: StringName = &""
## Text shown on the HUD tracker and in the quest start menu.
@export var text: String = ""
## How many times the event must happen. 1 shows a plain checkbox; more shows a
## counter such as 3/10.
@export_range(1, 999, 1, "or_greater") var count: int = 1
## The event that moves this objective forward. Built-in events:
## [code]entered:<scene file name>[/code] when a level loads (e.g. entered:sewers),
## [code]killed:<EnemyData id>[/code] when an enemy dies.
## Anything else can be reported by a QuestEventArea or by code.
@export var event: StringName = &""
## Objectives show in stage order: a stage appears once every required
## objective in the earlier stages is done. Same stage = shown together.
@export_range(0, 20, 1) var stage: int = 0
## Optional objectives never block the next stage or the quest's completion.
## Replaces the quest heading from this stage onward.
@export var tracker_title: String
@export var always_visible := false
@export var optional: bool = false
