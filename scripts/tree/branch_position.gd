@tool
extends TreeMarker
class_name BranchPosition

enum BranchSide { LEFT, RIGHT, BOTH }

## Force this branch to mirror left, right, or choose randomly.
@export var side: BranchSide = BranchSide.BOTH
