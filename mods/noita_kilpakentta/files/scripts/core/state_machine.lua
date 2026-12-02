-- Minimal frame-based state machine used by the match controller and the progression phase.
-- Usage:
--   local fsm = StateMachine.new({ lobby = { enter = fn, update = fn, exit = fn }, ... }, "lobby")
--   fsm:update()                     -- once per frame
--   fsm:go("countdown", payload)     -- switch state (calls exit, then enter(payload))
--   fsm:frames_in_state()
local StateMachine = {}
StateMachine.__index = StateMachine

function StateMachine.new(states, initial)
	local self = setmetatable({ states = states, current = nil, entered_frame = 0, data = {} }, StateMachine)
	if initial then self:go(initial) end
	return self
end

function StateMachine:go(name, payload)
	local old = self.current and self.states[self.current]
	if old and old.exit then old.exit(self, name) end
	self.current = name
	self.entered_frame = GameGetFrameNum()
	local new = self.states[name]
	assert(new, "unknown state: " .. tostring(name))
	if new.enter then new.enter(self, payload) end
end

function StateMachine:update()
	local s = self.current and self.states[self.current]
	if s and s.update then s.update(self) end
end

function StateMachine:frames_in_state()
	return GameGetFrameNum() - self.entered_frame
end

function StateMachine:is(name)
	return self.current == name
end

return StateMachine
