class_name StoryDef
extends MissionDef
## Several missions played as one: each chapter leads straight into the next,
## without an end screen between them. The missions know nothing of it and can be
## played on their own as before.
##
## Of the fields of MissionDef only the texts of the main menu are used here.
## The running story is Game.story, and Game.chapter the place in it.

@export var chapters: Array[StoryChapter] = []


func has_chapter(i: int) -> bool:
	return i >= 0 and i < chapters.size()


## "CHAPTER 2  ·  NIGHT SHIFT" while a story is played, else "".
static func chapter_line() -> String:
	var s: StoryDef = Game.story
	if s == null or not s.has_chapter(Game.chapter):
		return ""
	return "CHAPTER %d  ·  %s" % [Game.chapter + 1, s.chapters[Game.chapter].title.to_upper()]


## The words for a death in this chapter, or "".
static func lost() -> String:
	var s: StoryDef = Game.story
	return s.chapters[Game.chapter].lose_text if s and s.has_chapter(Game.chapter) else ""


## The opening cards of a mission as it is being played: the story's, if there
## is one with cards of its own for it.
static func opening(def: MissionDef) -> Array[String]:
	var s: StoryDef = Game.story
	if s and s.has_chapter(Game.chapter):
		var c := s.chapters[Game.chapter]
		if not c.cards.is_empty() and c.mission == def.resource_path:
			return c.cards
	return def.prologue
