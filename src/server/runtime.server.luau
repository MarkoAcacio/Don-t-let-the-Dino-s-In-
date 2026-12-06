--!strict

type Module = {
	OnInit: ((Module) -> ())?,
	OnStart: ((Module) -> ())?,
}

local Managers = script.Parent.Managers

local modules: { { Name: string, Module: Module } } = {}
for _, child in Managers:GetChildren() do
	if child:IsA("ModuleScript") then
		table.insert(modules, { Name = child.Name, Module = require(child) :: any })
	end
end
table.sort(modules, function(a, b)
	return a.Name < b.Name
end)

for _, entry in modules do
	local onInit = entry.Module.OnInit
	if onInit then
		onInit(entry.Module)
	end
end

for _, entry in modules do
	local onStart = entry.Module.OnStart
	if onStart then
		task.spawn(onStart, entry.Module)
	end
end
