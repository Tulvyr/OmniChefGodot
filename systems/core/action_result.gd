class_name ActionResult
extends RefCounted
## What happened when a game action ran: whether it worked, a message a player can read, and any
## details (for example, how many levels were gained).
##
## Rules return one of these instead of crashing on a bad request, so a screen can show the
## message ("Not enough free points: you have 2, need 3") and carry on.

var ok: bool = true
var message: String = ""
var details: Dictionary = {}


static func success(message_: String = "", details_: Dictionary = {}) -> ActionResult:
	var result: ActionResult = ActionResult.new()
	result.message = message_
	result.details = details_
	return result


static func failure(message_: String, details_: Dictionary = {}) -> ActionResult:
	var result: ActionResult = ActionResult.new()
	result.ok = false
	result.message = message_
	result.details = details_
	return result
