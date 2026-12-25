local Http = game:GetService("HttpService")
local History = game:GetService("ChangeHistoryService")
local LogService = game:GetService("LogService")
local Selection = game:GetService("Selection")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local URL, TOKEN = "https://health-take-stream-currently.trycloudflare.com", "Noname"
local button = plugin:CreateToolbar("My MCP"):CreateButton("Connect", "เชื่อมกับ Gemini", "")
local on = false

-- ดัก Log จาก LogService สำหรับเครื่องมือ get_logs
local recentLogs = {}
LogService.MessageOut:Connect(function(msg, msgType)
	table.insert(recentLogs, "[" .. os.date("%H:%M:%S") .. " " .. msgType.Name .. "] " .. tostring(msg))
	if #recentLogs > 100 then
		table.remove(recentLogs, 1)
	end
end)

local R6_PARENTS = {
	Torso = "HumanoidRootPart",
	Head = "Torso",
	["Left Arm"] = "Torso",
	["Right Arm"] = "Torso",
	["Left Leg"] = "Torso",
	["Right Leg"] = "Torso",
}

local function find(path)
	if not path or path == "" then return workspace end
	local obj = game
	for name in string.gmatch(path, "[^%.]+") do
		if obj ~= game or name ~= "game" then
			if obj == game then
				if name == "Workspace" or name == "workspace" then
					obj = workspace
				else
					local ok, svc = pcall(function() return game:GetService(name) end)
					if ok and svc then
						obj = svc
					else
						obj = obj:FindFirstChild(name)
					end
				end
			else
				obj = obj:FindFirstChild(name)
			end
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
		module = Instance.new("ModuleScript")
		module.Source = source
		chunk = require(module)
	end
	local result = chunk()
	if module then module:Destroy() end
	return result == nil and "done" or tostring(result)
end

local function vec3(v, default)
	if not v then return default or Vector3.zero end
	return Vector3.new(v.x or 0, v.y or 0, v.z or 0)
end

local function createModel(a)
	local parent = a.folder and find(a.folder) or workspace
	local model = Instance.new("Model")
	model.Name = a.name or "NewModel"
	local firstPart = nil
	local createdParts = {}

	for _, info in ipairs(a.parts or {}) do
		local className = info.class or "Part"
		local p = Instance.new(className)
		p.Name = info.name or className
		if className == "Part" and info.shape then
			p.Shape = Enum.PartType[info.shape]
		end
		p.Size = vec3(info.size, Vector3.new(1, 1, 1))
		local pos = vec3(info.pos, Vector3.zero)
		local rot = vec3(info.rot, Vector3.zero)
		p.CFrame = CFrame.new(pos) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))

		if info.color then
			p.Color = Color3.fromRGB(info.color.r or 160, info.color.g or 160, info.color.b or 160)
		end
		if info.material and Enum.Material[info.material] then
			p.Material = Enum.Material[info.material]
		end
		if info.transparency ~= nil then p.Transparency = info.transparency end
		if info.reflectance ~= nil then p.Reflectance = info.reflectance end
		p.Anchored = (info.anchored == nil) and true or info.anchored
		p.CanCollide = (info.can_collide == nil) and true or info.can_collide

		if info.mesh then
			local m = Instance.new("SpecialMesh")
			if info.mesh.type and Enum.MeshType[info.mesh.type] then
				m.MeshType = Enum.MeshType[info.mesh.type]
			end
			if info.mesh.scale then m.Scale = vec3(info.mesh.scale, Vector3.new(1, 1, 1)) end
			if info.mesh.mesh_id then m.MeshId = info.mesh.mesh_id end
			if info.mesh.texture_id then m.TextureId = info.mesh.texture_id end
			m.Parent = p
		end

		p.Parent = model
		if not firstPart then firstPart = p end
		table.insert(createdParts, p)
	end

	if firstPart then
		model.PrimaryPart = firstPart
		if a.weld then
			for i = 2, #createdParts do
				local w = Instance.new("WeldConstraint")
				w.Part0 = firstPart
				w.Part1 = createdParts[i]
				w.Parent = firstPart
			end
		end
	end

	model.Parent = parent
	return "created model " .. model.Name .. " (" .. #createdParts .. " parts)"
end

local function createAnimation(a)
	local target = a.target and find(a.target) or game:GetService("ServerStorage")
	local seq = Instance.new("KeyframeSequence")
	seq.Name = a.name or "NewAnimation"
	seq.Loop = (a.loop == nil) and true or a.loop
	if a.priority and Enum.AnimationPriority[a.priority] then
		seq.Priority = Enum.AnimationPriority[a.priority]
	end

	local kfCount = 0
	for _, kfData in ipairs(a.keyframes or {}) do
		local kf = Instance.new("Keyframe")
		kf.Time = kfData.time or 0
		kf.Name = "Keyframe_" .. tostring(kf.Time)
		kfCount += 1

		local poseMap = {}
		local parentMap = {}

		for _, pd in ipairs(kfData.poses or {}) do
			local pose = Instance.new("Pose")
			pose.Name = pd.part
			local pos = vec3(pd.pos, Vector3.zero)
			local rot = vec3(pd.rot, Vector3.zero)
			pose.CFrame = CFrame.new(pos) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
			if pd.easing_style and Enum.PoseEasingStyle[pd.easing_style] then
				pose.EasingStyle = Enum.PoseEasingStyle[pd.easing_style]
			end
			if pd.easing_direction and Enum.PoseEasingDirection[pd.easing_direction] then
				pose.EasingDirection = Enum.PoseEasingDirection[pd.easing_direction]
			end
			poseMap[pd.part] = pose
			parentMap[pd.part] = pd.parent or R6_PARENTS[pd.part]
		end

		for name, pose in pairs(poseMap) do
			local pName = parentMap[name]
			if pName and poseMap[pName] then
				pose.Parent = poseMap[pName]
			else
				pose.Parent = kf
			end
		end

		kf.Parent = seq
	end

	seq.Parent = target
	return "created animation " .. seq.Name .. " (" .. kfCount .. " keyframes) in " .. target:GetFullName()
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
	a = a or {}
	local changes = tool == "run_luau" or tool == "create_script"
		or tool == "create_model" or tool == "create_animation"
		or tool == "create_instance" or tool == "set_lighting"
		or (tool == "create_part" and lastTool ~= "create_part")
	if changes then backup() end
	lastTool = tool

	if tool == "undo" then
		return undo()
	elseif tool == "run_luau" then
		return runLuau(a.code)
	elseif tool == "create_model" then
		return createModel(a)
	elseif tool == "create_animation" then
		return createAnimation(a)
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

	-- เครื่องมือ Diagnostic & Roblox Studio
	elseif tool == "get_logs" then
		local limit = a.limit or 50
		local startIdx = math.max(1, #recentLogs - limit + 1)
		local out = {}
		for i = startIdx, #recentLogs do
			table.insert(out, recentLogs[i])
		end
		if a.clear then
			recentLogs = {}
		end
		return #out > 0 and table.concat(out, "\n") or "(no logs)"

	elseif tool == "get_selection" then
		local sel = Selection:Get()
		if #sel == 0 then return "(nothing selected)" end
		local out = {}
		for _, obj in ipairs(sel) do
			table.insert(out, obj:GetFullName() .. " [" .. obj.ClassName .. "]")
		end
		return table.concat(out, "\n")

	elseif tool == "select_objects" then
		local targets = {}
		for _, p in ipairs(a.paths or {}) do
			local ok, obj = pcall(find, p)
			if ok and obj then
				table.insert(targets, obj)
			end
		end
		Selection:Set(targets)
		return "Selected " .. #targets .. " object(s)"

	elseif tool == "focus_camera" then
		local cam = workspace.CurrentCamera
		if not cam then return "ERROR: No CurrentCamera" end
		local targetPos
		if a.path and a.path ~= "" then
			local obj = find(a.path)
			if obj:IsA("BasePart") then
				targetPos = obj.Position
			elseif obj:IsA("Model") then
				targetPos = obj:GetPivot().Position
			else
				return "ERROR: Object has no 3D position"
			end
		elseif a.x and a.y and a.z then
			targetPos = Vector3.new(a.x, a.y, a.z)
		else
			return "ERROR: Provide path or x, y, z"
		end
		local dist = a.distance or 20
		local camPos = targetPos + Vector3.new(dist * 0.7, dist * 0.5, dist * 0.7)
		cam.CFrame = CFrame.lookAt(camPos, targetPos)
		return string.format("Camera focused on (%.1f, %.1f, %.1f)", targetPos.X, targetPos.Y, targetPos.Z)

	elseif tool == "create_instance" then
		local parent = find(a.parent or "Workspace")
		local inst = Instance.new(a.class_name)
		inst.Name = a.name
		inst.Parent = parent
		return "Created " .. inst:GetFullName() .. " [" .. inst.ClassName .. "]"

	elseif tool == "set_lighting" then
		if a.clock_time ~= nil then Lighting.ClockTime = a.clock_time end
		if a.brightness ~= nil then Lighting.Brightness = a.brightness end
		if a.fog_end ~= nil then Lighting.FogEnd = a.fog_end end
		if a.ambient_r ~= nil and a.ambient_g ~= nil and a.ambient_b ~= nil then
			Lighting.Ambient = Color3.fromRGB(a.ambient_r, a.ambient_g, a.ambient_b)
		end
		return string.format("Lighting updated (ClockTime=%.1f, Brightness=%.1f)", Lighting.ClockTime, Lighting.Brightness)

	elseif tool == "raycast_view" then
		local cam = workspace.CurrentCamera
		if not cam then return "ERROR: No CurrentCamera" end
		local dist = a.distance or 200
		local result = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * dist)
		if not result then return "Nothing hit within " .. dist .. " studs" end
		return string.format("Hit: %s [%s] at distance %.1f studs, pos (%.1f, %.1f, %.1f)",
			result.Instance:GetFullName(), result.Instance.ClassName, result.Distance,
			result.Position.X, result.Position.Y, result.Position.Z)

	elseif tool == "get_studio_state" then
		local mode = RunService:IsRunning() and (RunService:IsClient() and "Play (Client)" or "Play (Server)") or "Edit"
		local cam = workspace.CurrentCamera
		local camPos = cam and string.format("(%.1f, %.1f, %.1f)", cam.CFrame.Position.X, cam.CFrame.Position.Y, cam.CFrame.Position.Z) or "nil"
		local partCount = 0
		for _, v in ipairs(workspace:GetDescendants()) do
			if v:IsA("BasePart") then partCount += 1 end
		end
		local previewFolder = workspace:FindFirstChild("_MCPPreview")
		local previewCount = previewFolder and #previewFolder:GetChildren() or 0
		return string.format("Mode: %s | Workspace Parts: %d | Camera: %s | _MCPPreview items: %d",
			mode, partCount, camPos, previewCount)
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
