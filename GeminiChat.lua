local Http = game:GetService("HttpService")
local TOKEN = "Noname"

local button = plugin:CreateToolbar("Gemini"):CreateButton("Ask", "ถาม Gemini", "")
local gui = plugin:CreateDockWidgetPluginGui("GeminiChat",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 320, 400, 250, 250))
gui.Title = "Gemini"

local function make(class, y, h, text)
	local o = Instance.new(class)
	o.Position, o.Size = UDim2.new(0, 0, y, 0), UDim2.new(1, 0, h, 0)
	o.Text, o.TextWrapped, o.TextSize = text, true, 16
	o.Parent = gui
	return o
end

local input = make("TextBox", 0, 0.25, "")
input.PlaceholderText, input.ClearTextOnFocus, input.MultiLine = "พิมพ์คำถาม", false, true
local send = make("TextButton", 0.25, 0.1, "ส่ง")
local output = make("TextBox", 0.35, 0.65, "")
output.TextEditable, output.ClearTextOnFocus = false, false
output.TextYAlignment = Enum.TextYAlignment.Top

button.Click:Connect(function() gui.Enabled = not gui.Enabled end)

send.Activated:Connect(function()
	output.Text = "กำลังคิด..."
	local ok, res = pcall(Http.RequestAsync, Http, {
		Url = "http://127.0.0.1:8899", Method = "POST",
		Headers = {["X-Token"] = TOKEN, ["Content-Type"] = "text/plain"},
		Body = input.Text,
	})
	output.Text = ok and res.Body or tostring(res)
end)
