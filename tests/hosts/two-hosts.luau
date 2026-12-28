-- Stands in for `cx.hosts:list()` in check.mjs's copy, as a headless Tern has
-- no remote host: the first session is this Mac's, the others another's.
return function(cx: any): any
	local mine, theirs = {}, {}
	for i, session in cx.session:sessions() do
		table.insert(if i == 1 then mine else theirs, session.id)
	end
	return {
		{ id = 0, name = "macOS", kind = "local", state = "connected", sessions = mine },
		{ id = 1, name = "Ann@PC", kind = "remote", state = "connected", sessions = theirs },
	}
end
