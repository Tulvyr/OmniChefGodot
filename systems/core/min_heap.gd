class_name MinHeap
extends RefCounted
## A min-heap of (key, value) pairs: [method pop] always returns the value with the smallest
## key. Used for path finding and the world generator's water flood. Values are whole numbers
## (hex indexes).

var _keys: PackedFloat32Array = PackedFloat32Array()
var _values: PackedInt32Array = PackedInt32Array()


func is_empty() -> bool:
	return _values.is_empty()


func size() -> int:
	return _values.size()


func push(key: float, value: int) -> void:
	_keys.append(key)
	_values.append(value)
	var at: int = _values.size() - 1
	while at > 0:
		var parent: int = (at - 1) / 2
		if _keys[parent] <= key:
			break
		_keys[at] = _keys[parent]
		_values[at] = _values[parent]
		at = parent
	_keys[at] = key
	_values[at] = value


## The value with the smallest key, removed from the heap. Call only when not empty.
func pop() -> int:
	var top: int = _values[0]
	var last_key: float = _keys[_keys.size() - 1]
	var last_value: int = _values[_values.size() - 1]
	_keys.resize(_keys.size() - 1)
	_values.resize(_values.size() - 1)
	var count: int = _values.size()
	if count == 0:
		return top
	var at: int = 0
	while true:
		var child: int = at * 2 + 1
		if child >= count:
			break
		if child + 1 < count and _keys[child + 1] < _keys[child]:
			child += 1
		if _keys[child] >= last_key:
			break
		_keys[at] = _keys[child]
		_values[at] = _values[child]
		at = child
	_keys[at] = last_key
	_values[at] = last_value
	return top
