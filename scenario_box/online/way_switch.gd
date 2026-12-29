extends RefCounted
## Whether windows and battle use the way of docs/way.md. Off: everything is as before, and nothing that another player sends changes
## the battle. The only switch for this. Tests set it, players can't.

static var ON := false
## Whether the story of a match goes over the way, too, and not through the lobby's notes. Only counts with `ON`.
static var STORY := false
