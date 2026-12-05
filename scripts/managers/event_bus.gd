extends Node

## Global gameplay signal hub. This node holds no state and implements no
## logic: it lets systems announce events without referencing each other.
##
## Rule of thumb: if a manager owns the state, keep the signal on that manager
## ([code]GameManager.state_changed[/code], [code]AudioManager.bus_volume_changed[/code]).
## Use EventBus for gameplay events that cross systems or have no single owner.
##
## Signals emit synchronously. Connect listeners in [code]_ready()[/code], and
## use [code]CONNECT_DEFERRED[/code] if an emit can free listening nodes
## mid-signal.

## Emitted when the player dies. [code]player[/code] is the dying player node.
signal player_died(player: Node)
## Emitted when any source kills the player. [code]death_type[/code] is the
## message fragment shown on the death screen (e.g. "don't fall in the trap next time...").
signal player_killed(death_type: String, source: Node)
## Emitted when current or maximum health changes (damage, healing, upgrades).
signal health_changed(current: int, maximum: int)
## Emitted whenever the score changes.
signal score_changed(score: int)
## Emitted when an item is collected. [code]item_id[/code] identifies its type.
signal item_collected(item_id: StringName)
## Emitted after a level is completed. [code]level_path[/code] is its resource path.
signal level_completed(level_path: String)

signal poop_changed(poop_count: int)

signal max_poops_changed(max_poops: int)
# Replace or extend the starter signals above for your game, then emit them
# with: EventBus.score_changed.emit(100)
