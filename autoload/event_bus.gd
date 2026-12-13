extends Node
## Always-on helper: game-wide news that systems announce and others react to.
##
## Only for news between systems that don't own each other (a battle ending changes Champion
## loyalty). A system talking to its own parts calls them directly, and the rules tell their own
## screen what changed with their own signals. Signals are named in the past tense.

## A new game was started (GameState.new_game).
signal game_started
## A saved game was loaded (GameState.load_game).
signal game_loaded
