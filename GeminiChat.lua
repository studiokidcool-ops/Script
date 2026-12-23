local Http = game:GetService("HttpService")
local History = game:GetService("ChangeHistoryService")

local URL, TOKEN = "https://pciij-66-253-28-29.run.pinggy-free.link", "Noname"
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

local function runLuau(code)
	local source = "return function()\n" .. code .. "\nend"
	local module
	local ok, chunk = pcall(function()
		return assert(loadstring(source))()
	end)
	if not ok then
		-- ถ้าใช้ loadstring ไม่ได้ ให้ลองผ่าน ModuleScript
		module = Instance.new("ModuleScript")
		module.Source = source
		chunk = require(module)
	end
	local result = chunk()
	if module then module:Destroy() end
	return result == nil and "done" or tostring(result)
end

local SERVICES = {"Workspace", "Lighting", "ReplicatedStorage", "ServerScriptService",
	"ServerStorage", "StarterGui", "StarterPack"}
local backups, lastTool = {}, nil

local function items(service)
	local list = {}
	for _, c in game:GetService(service):GetChildren() do
		if c.Archivable and not c:IsA("Terrain") and not c:IsA("Camera") then
			table.insert(list, c)
		end
	end
	return list
end

local function backup()
	local b = {}
	for _, name in SERVICES do
		b[name] = {}
		for _, c in items(name) do
			table.insert(b[name], c:Clone())
		end
	end
	local ok, err = pcall(function()
		b.terrain = workspace.Terrain:CopyRegion(workspace.Terrain.MaxExtents)
	end)
	if not ok then warn("MyMCP: สำรอง Terrain ไม่ได้", err) end
	table.insert(backups, b)
	if #backups > 10 then table.remove(backups, 1) end
end

local function undo()
	local b = table.remove(backups)
	if not b then return "ERROR: no backup" end
	for _, name in SERVICES do
		for _, c in items(name) do
			pcall(c.Destroy, c)
		end
		for _, c in b[name] do
			c.Parent = game:GetService(name)
		end
	end
	if b.terrain then
		workspace.Terrain:Clear()
		workspace.Terrain:PasteRegion(b.terrain, workspace.Terrain.MaxExtents.Min, true)
	end
	return "restored. backups left: " .. #backups
end

local function run(tool, a)
	local changes = tool == "run_luau" or tool == "create_script"
		or (tool == "create_part" and lastTool ~= "create_part")
	if changes then backup() end
	lastTool = tool
	if tool == "undo" then
		return undo()
	elseif tool == "run_luau" then
		return runLuau(a.code)
	elseif tool == "list_map" then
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
		if not ok then
			warn("MyMCP:", res)
			task.wait(2)
		elseif not res.Success then
			warn("MyMCP:", res.StatusCode)
			task.wait(2)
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
