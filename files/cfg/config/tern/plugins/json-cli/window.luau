--!strict

-- `tern open --preview FILE.json` opens FILE in the jsonx plugin's JSON Explorer block.
-- jsonx leaves `tern open` (origin "cli") to the editor, because EDITOR='tern open --wait'
-- must edit text. Only the --preview form is claimed here, so plain `tern open` still edits.
-- The Nushell command `jsonx FILE` runs this form.

tern.route.open(function(req: OpenRequest, _cx: WindowCx): RouteDecision?
	if req.origin ~= "cli" or req.how ~= "preview" then
		return nil
	end

	if string.lower(string.sub(req.path, -5)) ~= ".json" then
		return nil
	end

	return { block = "jsonx.explorer", args = { req.path } }
end)
