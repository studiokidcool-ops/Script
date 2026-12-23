local Http = game:GetService("HttpService")
local History = game:GetService("ChangeHistoryService")

local URL, TOKEN = "http://127.0.0.1:8900", "Noname"
local button = plugin:CreateToolbar("My MCP"):CreateButton("Connect", "เชื่อมกับ Gemini", "")
local on = false

local function find(path)
	local obj = game
	for name in string.gmatch(path, "[^%.]+") do
		if obj ~= game or name ~= "game" then
			obj = obj:FindFirstChild(name)
			if not obj then error("not found: " .. path) end
		end
	end
	return obj
end

local function describe(o)
	local t = o.Name .. " [" .. o.ClassName .. "]"
	if o:IsA("BasePart") then
		t ..= " pos=(" .. tostring(o.Position) .. ") size=(" .. tostring(o.Size) .. ") color=#" .. o.Color:ToHex()
	elseif #o:GetChildren() > 0 then
		t ..= " children=" .. #o:GetChildren()
	end
	return t
end

local function run(tool, a)
	if tool == "list_map" then
		local lines = {}
		local children = find(a.path or "Workspace"):GetChildren()
		for i, child in children do
			if i > 200 then
				table.insert(lines, "... and " .. (#children - 200) .. " more")
				break
			end
			table.insert(lines, describe(child))
		end
		return #lines > 0 and table.concat(lines, "\n") or "empty"
	elseif tool == "read_script" then
		return find(a.path).Source
	elseif tool == "create_part" then
		local parent = workspace
		if a.folder then
			parent = workspace:FindFirstChild(a.folder)
			if not parent then
				parent = Instance.new("Folder")
				parent.Name = a.folder
				parent.Parent = workspace
			end
		end
		local p = Instance.new("Part")
		p.Name, p.Anchored = a.name, true
		p.Shape = Enum.PartType[a.shape or "Block"]
		p.Size = Vector3.new(a.sx, a.sy, a.sz)
		p.Position = Vector3.new(a.x, a.y, a.z)
		-- ทรงกระบอกของ Roblox นอนตามแกน X จึงต้องตั้งขึ้น
		if a.shape == "Cylinder" then
			p.Size = Vector3.new(a.sy, a.sx, a.sz)
			p.Orientation = Vector3.new(0, 0, 90)
		end
		p.Color = Color3.fromRGB(a.r or 160, a.g or 160, a.b or 160)
		p.Parent = parent
		return "created " .. a.name
	elseif tool == "create_script" then
		local s = Instance.new("Script")
		s.Name, s.Source = a.name, a.source
		s.Parent = game:GetService("ServerScriptService")
		return "created script " .. a.name
	end
	return "ERROR: unknown tool"
end

local function loop()
	while on do
		local ok, res = pcall(Http.RequestAsync, Http, {Url = URL, Headers = {["X-Token"] = TOKEN}})
		if ok and res.Success then
			local job = Http:JSONDecode(res.Body)
			if job.id then
				local done, result = pcall(run, job.tool, job.args)
				History:SetWaypoint("MyMCP " .. job.tool)
				pcall(Http.RequestAsync, Http, {
					Url = URL, Method = "POST",
					Headers = {["X-Token"] = TOKEN, ["Content-Type"] = "application/json"},
					Body = Http:JSONEncode({id = job.id, result = done and result or ("ERROR: " .. tostring(result))}),
				})
			end
		end
		task.wait(0.2)
	end
end

button.Click:Connect(function()
	on = not on
	button:SetActive(on)
	print(on and "MyMCP: เปิด" or "MyMCP: ปิด")
	if on then task.spawn(loop) end
end)
