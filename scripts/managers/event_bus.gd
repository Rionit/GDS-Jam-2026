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
## Emitted when current or maximum health changes (damage, healing, upgrades).
signal health_changed(current: int, maximum: int)
## Emitted whenever the score changes.
signal score_changed(score: int)
## Emitted when an item is collected. [code]item_id[/code] identifies its type.
signal item_collected(item_id: StringName)
## Emitted after a level is completed. [code]level_path[/code] is its resource path.
signal level_completed(level_path: String)
## Emitted when the player's head-bob preference changes in Settings.
## The active player controller applies it immediately.
signal headbob_setting_changed(enabled: bool)

# Replace or extend the starter signals above for your game, then emit them
# with: EventBus.score_changed.emit(100)
