class_name StoryChapter
extends Resource
## One chapter of a story (StoryDef): a mission, and how the story leads into it.

## The mission played: a MissionDef resource.
@export_file("*.tres") var mission := ""
## Shown before it in place of the mission's own opening (MissionDef.prologue).
## Empty: the mission's own.
@export_multiline var cards: Array[String] = []
