--[[-- Control - Virtual Layer
Stores solar panels, accumulators and landfill in a virtual layer which produces power through interface entities
]]

local ExpUtil = require("modules/exp_util")
local Storage = require("modules/exp_util/storage")
local Feature = require("modules/exp_scenario/features")
local AllowedItemTypes = require("modules/exp_scenario/config/vlayer_items")

local feature, config = Feature.register("vlayer", {
    unlimited_capacity = false, -- an unlimited energy capacity, accumulators are not required
    unlimited_surface_area = false, -- an unlimited surface area, landfill is not required
    global_surface = false, -- every surface point to the main surface, allowing sharing of power and item
    gui_disp_amount = 2, -- How many rows of item on the GUI
    landfill_area = 20, -- How much area a landfill provide
    interface_limit = { -- how many of each interface per surface can exist
        energy = 1, -- >1 allows for disconnected power networks to receive power
        circuit = -1,
        storage_input = -1,
        storage_output = 1, -- >0 allows for item teleportation of the allowed items
    },
})

local update_tick_storage = 60 -- How frequent the storage updates, in tick
local update_tick_energy = 10 -- How frequent the energy updates, in tick

local format = string.format
local concat = table.concat
local floor = math.floor
local min = math.min
local max = math.max
local mega = 1000000

--- @alias ExpScenario_Vlayer.InterfaceType "energy" | "circuit" | "storage_input" | "storage_output"

--- @class Vlayer.ItemProperties
--- @field required_area number
--- @field production table<number, number>? Power output in MW with a quality level key
--- @field input_limit table<number, number>? Power input limit in MW with a quality level key
--- @field output_limit table<number, number>? Power output limit in MW with a quality level key
--- @field capacity table<number, number>? Power capacity in MJ with a quality level key
--- @field surface_area number?

--- @class ExpScenario_Vlayer.Interfaces
--- @field energy LuaEntity[]
--- @field circuit LuaEntity[]
--- @field storage_input LuaEntity[]
--- @field storage_output LuaEntity[]

--- @class ExpScenario_Vlayer.Properties
--- @field total_surface_area number Tiles provided by landfill
--- @field used_surface_area number Tiles taken by allocated items
--- @field total_production number MW of every solar panel stored, allocated or not
--- @field production number Power output
--- @field input_limit number Power input limit
--- @field output_limit number Power output limit
--- @field capacity number MJ the allocated accumulators can hold

--- @class ExpScenario_Vlayer.Storage
--- @field items table<string, table<number, number>> Every stored item, allocated or not
--- @field unallocated table<string, table<number, number>> Items waiting for surface area
--- @field energy number J

--- @class ExpScenario_Vlayer.Statistics
--- @field total_surface_area number
--- @field used_surface_area number
--- @field remaining_surface_area number Surface area left after the unallocated items are counted
--- @field surface_area number
--- @field production_multiplier number
--- @field energy_max number W when the sun is up
--- @field energy_production number W right now
--- @field energy_total_production number W sustained if every stored solar panel was allocated
--- @field energy_sustained number W averaged over a day
--- @field energy_input_limit number W input limit of storage,
--- @field energy_output_limit number W output limit of storage,
--- @field energy_capacity number J
--- @field energy_storage number J

--- @class ExpScenario_Vlayer.SurfaceData
--- @field interfaces ExpScenario_Vlayer.Interfaces
--- @field properties ExpScenario_Vlayer.Properties
--- @field storage ExpScenario_Vlayer.Storage

--- @alias ExpScenario_Vlayer.Data ExpScenario_Vlayer.SurfaceData[]

--- @class ExpScenario_Vlayer
local Vlayer = {
    config = config,
    feature = feature,
    --- @package
    events = {},
    --- @package
    on_nth_tick = {},
}

local quality_level_to_name = {}
local quality_name_to_level = {}

for _, q in pairs(prototypes.quality) do
    quality_level_to_name[q.level] = q.name
    quality_name_to_level[q.name] = q.level
end

--- The properties of every allowed item, values are per tick in MW or MJ
local allowed_items = {} --- @type table<string, Vlayer.ItemProperties>

for _, type_name in pairs(AllowedItemTypes) do
    local items_in_category = prototypes.get_entity_filtered{
        filters = { filter = "type", type = type_name },
    }

    for item_name, item in pairs(items_in_category) do
        local source_prototype = item.electric_energy_source_prototype

        local output_limit = {}
        local input_limit = {}
        local production = {}
        local capacity = {}

        for level, quality_name in pairs(quality_level_to_name) do
            local quality = prototypes.quality[quality_name]

            production[level] = (item.get_max_energy_production(quality_name) or 0) * 60 / mega

            local output_flow_limit = source_prototype
                and source_prototype.get_output_flow_limit(quality_name) * 60 / mega
                or 0

            if output_flow_limit ~= math.huge and output_flow_limit ~= -math.huge then
                output_limit[level] = output_flow_limit
            end

            local input_flow_limit = source_prototype
                and source_prototype.get_input_flow_limit(quality_name) * 60 / mega
                or 0

            if input_flow_limit ~= math.huge and input_flow_limit ~= -math.huge then
                input_limit[level] = input_flow_limit
            end

            capacity[level] = source_prototype
                and source_prototype.buffer_capacity * quality.accumulator_capacity_multiplier / mega
                or 0
        end

        allowed_items[item_name] = {
            required_area = item.tile_width * item.tile_height,
            output_limit = output_limit,
            input_limit = input_limit,
            production = production,
            capacity = capacity,
        }

        log(helpers.table_to_json(allowed_items[item_name]))
    end
end

allowed_items["landfill"] = {
    required_area = 0,
    surface_area = config.landfill_area
}

--- @type ExpScenario_Vlayer.Data
local script_data = {}
Storage.register(script_data, function(tbl)
    script_data = tbl
end)

--- @param surface_index number
--- @return ExpScenario_Vlayer.SurfaceData
local function get_surface_data(surface_index)
    if config.global_surface then
        surface_index = 1
    end

    local surface_data = script_data[surface_index]
    if not surface_data then
        surface_data = {
            interfaces = {
                energy = {},
                circuit = {},
                storage_input = {},
                storage_output = {},
            },
            properties = {
                total_surface_area = 0,
                used_surface_area = 0,
                total_production = 0,
                production = 0,
                input_limit = 0,
                output_limit = 0,
                capacity = 0,
            },
            storage = {
                items = {},
                unallocated = {},
                energy = 0,
            }
        }
        script_data[surface_index] = surface_data
    end
    
    return surface_data
end

--- Interface entities are neutral so players can not mine them, these are the prototypes used for each type
--- @type table<ExpScenario_Vlayer.InterfaceType, string>
local interface_names = {
    energy = "electric-energy-interface",
    circuit = "constant-combinator",
    storage_input = "storage-chest",
    storage_output = "requester-chest",
}

--- @type table<string, ExpScenario_Vlayer.InterfaceType>
local interface_types = {}
for interface_type, name in pairs(interface_names) do
    interface_types[name] = interface_type
end

--- Statistics exposed on circuit interfaces and the signal each is sent as
--- @type table<string, string>
local circuit_signals = {
    total_surface_area = "signal-A",
    used_surface_area = "signal-U",
    remaining_surface_area = "signal-R",
    production_multiplier = "signal-M",
    energy_production = "signal-P",
    energy_sustained = "signal-S",
    energy_input_limit = "signal-I",
    energy_output_limit = "signal-O",
    energy_capacity = "signal-C",
    energy_storage = "signal-E",
}

local circuit_description = ""
do
    local parts = {}
    for stat_name, signal_name in pairs(circuit_signals) do
        parts[#parts + 1] = format("[virtual-signal=%s] = %s", signal_name, stat_name:gsub("_", " "))
    end
    circuit_description = concat(parts, "\n")
end

--- Get every stored item keyed by name, allocated or not
--- @param surface_index number Surface index
--- @return table<string, table<number, number>>
function Vlayer.get_items(surface_index)
    local surface_data = get_surface_data(surface_index)
    return surface_data.storage.items
end

--- Get the items waiting for surface area keyed by name
--- @param surface_index number Surface index
--- @return table<string, table<number, number>>
function Vlayer.get_unallocated_items(surface_index)
    local surface_data = get_surface_data(surface_index)
    return surface_data.storage.unallocated
end

--- Get the items which contribute to the properties keyed by name
--- @param surface_index number Surface index
--- @return table<string, table<number, number>>
function Vlayer.get_allocated_items(surface_index)
    local allocated = {}
    local surface_data = get_surface_data(surface_index)
    local storage = surface_data.storage
    local unallocated = storage.unallocated
    for name, items in pairs(storage.items) do
        local allocated_count = {}
        local unallocated_count = unallocated[name]
        for quality, count in pairs(items) do
            allocated_count[quality] = count - (unallocated_count and unallocated_count[quality] or 0)
        end
        allocated[name] = allocated_count
    end
    return allocated
end

--- Get the interface entities of each type, do not modify
--- @param surface_index number Surface index
--- @return ExpScenario_Vlayer.Interfaces
function Vlayer.get_interfaces(surface_index)
    local surface_data = get_surface_data(surface_index)
    return surface_data.interfaces
end

--- Get the signal each statistic is sent as on circuit interfaces
--- @return table<string, string>
function Vlayer.get_circuits()
    return circuit_signals
end

--- Surface area left once the unallocated items have taken what they need
--- @param surface_index number Surface index
--- @return number
local function get_remaining_surface_area(surface_index)
    local surface_data = get_surface_data(surface_index)
    local properties = surface_data.properties
    local unallocated = surface_data.storage.unallocated
    local remaining = properties.total_surface_area - properties.used_surface_area
    for name, qnc in pairs(unallocated) do
        for _, count in pairs(qnc) do
            remaining = remaining - allowed_items[name].required_area * count
        end
    end
    return remaining
end

--- Fraction of solar production available right now, from the darkness of a real surface or the config day cycle
--- @param surface_index number Surface index
--- @return number
local function get_production_multiplier(surface_index)
    local surface = assert(game.get_surface(config.global_surface and 1 or surface_index))
    local multiplier = surface.solar_power_multiplier
    if surface.always_day then
        return multiplier
    end

    if surface.darkness then
        local brightness = 1 - surface.darkness
        if brightness < surface.min_brightness then
            return 0
        end
        return multiplier * (brightness - surface.min_brightness) / (1 - surface.min_brightness)
    end

    local daytime = (game.tick % surface.ticks_per_day) / surface.ticks_per_day
    surface.daytime = daytime
    if daytime <= surface.dusk then
        return multiplier
    elseif daytime <= surface.evening then
        return multiplier * (1 - (daytime - surface.dusk) / (surface.evening - surface.dusk))
    elseif daytime <= surface.morning then
        return 0
    elseif daytime <= surface.dawn then
        return multiplier * (daytime - surface.morning) / (surface.dawn - surface.morning)
    end
    return multiplier
end

--- Fraction of solar production averaged over a whole day, sunrise and sunset count for half
--- @param surface_index number Surface index
--- @return number
local function get_sustained_multiplier(surface_index)
    local surface = assert(game.get_surface(config.global_surface and 1 or surface_index))
    local multiplier = surface.solar_power_multiplier
    if surface.always_day then
        return multiplier
    end

    local day_duration = 1 - surface.dawn + surface.dusk
    local sunset_duration = surface.evening - surface.dusk
    local sunrise_duration = surface.dawn - surface.morning
    return multiplier * (day_duration + 0.5 * (sunset_duration + sunrise_duration))
end

--- Apply the properties of an item to the layer, a negative count deallocates
--- @param surface_index number Surface index
--- @param name string
--- @param count number
--- @param quality_level number
local function allocate_item(surface_index, name, count, quality_level)
    local item = allowed_items[name]
    local surface_data = get_surface_data(surface_index)
    local properties = surface_data.properties
    if item.production then
        local prod = item.production[quality_level] * count
        properties.production = properties.production + prod
        properties.total_production = properties.total_production + prod
    end
    for _, prop in pairs{"input_limit", "output_limit", "capacity"} do
        local value = item[prop] and item[prop][quality_level]
        if value and value > 0 then
            properties[prop] = properties[prop] + value * count
        end
    end
    if item.surface_area and item.surface_area > 0 then
        properties.total_surface_area = properties.total_surface_area + item.surface_area * count
    end
    if item.required_area and item.required_area > 0 then
        properties.used_surface_area = properties.used_surface_area + item.required_area * count
    end
end

--- Count the production of items which are stored but not allocated, so the total shows what more surface area would give
--- @param surface_index number Surface index
--- @param name string
--- @param count number
--- @param quality_level number
local function count_unallocated_production(surface_index, name, count, quality_level)
    local item = allowed_items[name]
    local surface_data = get_surface_data(surface_index)
    local properties = surface_data.properties
    if item.production then
        properties.total_production = properties.total_production + item.production[quality_level] * count
    end
end

--- Store an item, it is allocated straight away when there is surface area for it
--- @param surface_index number Surface index
--- @param name string
--- @param count number
--- @param quality_level number
function Vlayer.insert_item(surface_index, name, count, quality_level)
    local item = assert(allowed_items[name], "Item not allowed in the vlayer: " .. name)
    local surface_data = get_surface_data(surface_index)
    local storage = surface_data.storage
    if not storage.items[name] then storage.items[name] = {} end
    if not storage.unallocated[name] then storage.unallocated[name] = {} end
    storage.items[name][quality_level] = (storage.items[name][quality_level] or 0) + count

    if config.unlimited_surface_area or item.required_area == 0 then
        allocate_item(surface_index, name, count, quality_level)
        return
    end

    local properties = surface_data.properties
    local surplus_area = properties.total_surface_area - properties.used_surface_area
    local allocated = min(count, floor(surplus_area / item.required_area))
    if allocated > 0 then
        allocate_item(surface_index, name, allocated, quality_level)
    end

    local unallocated = count - allocated
    if unallocated > 0 then
        storage.unallocated[name][quality_level] = (storage.unallocated[name][quality_level] or 0) + unallocated
        count_unallocated_production(surface_index, name, unallocated, quality_level)
    end
end

--- Take an item out, unallocated items go first and landfill can only go while nothing is using its area
--- @param surface_index number Surface index
--- @param name string
--- @param count number
--- @param quality_level number
--- @return number # The count actually removed
function Vlayer.remove_item(surface_index, name, count, quality_level)
    local item = assert(allowed_items[name], "Item not allowed in the vlayer: " .. name)
    local surface_data = get_surface_data(surface_index)
    local storage = surface_data.storage
    local removed = 0

    if not config.unlimited_surface_area and item.required_area > 0 then
        local unallocated = storage.unallocated[name] and storage.unallocated[name][quality_level] or 0
        if unallocated > 0 then
            removed = min(count, unallocated)
            storage.items[name][quality_level] = storage.items[name][quality_level] - removed
            storage.unallocated[name][quality_level] = unallocated - removed
            count_unallocated_production(surface_index, name, -removed, quality_level)
            count = count - removed
            if count == 0 then
                return removed
            end
        end
    end

    local properties = surface_data.properties
    local deallocate = min(count, storage.items[name][quality_level])
    if item.surface_area and item.surface_area > 0 then
        local surplus_area = properties.total_surface_area - properties.used_surface_area
        deallocate = min(deallocate, floor(surplus_area / item.surface_area))
        if deallocate <= 0 then
            return removed
        end
    end

    storage.items[name][quality_level] = storage.items[name][quality_level] - deallocate
    allocate_item(surface_index, name, -deallocate, quality_level)
    return removed + deallocate
end

--- Add or take energy, used by other modules which spend the stored energy
--- @param surface_index number Surface index
--- @param energy number J, negative to take
--- @return number # J stored afterwards
function Vlayer.energy_changed(surface_index, energy)
    local surface_data = get_surface_data(surface_index)
    local storage = surface_data.storage
    storage.energy = storage.energy + energy
    return storage.energy
end

--- Get the statistics of the layer
--- @param surface_index number Surface index
--- @return ExpScenario_Vlayer.Statistics
function Vlayer.get_statistics(surface_index)
    local surface_data = get_surface_data(surface_index)
    local properties = surface_data.properties
    local production = properties.production * mega
    local production_multiplier = get_production_multiplier(surface_index)
    local sustained_multiplier = get_sustained_multiplier(surface_index)
    local remaining_surface_area = get_remaining_surface_area(surface_index)

    return {
        total_surface_area = properties.total_surface_area,
        used_surface_area = properties.used_surface_area,
        remaining_surface_area = remaining_surface_area,
        surface_area = properties.total_surface_area - remaining_surface_area,
        production_multiplier = production_multiplier,
        energy_max = production,
        energy_production = production * production_multiplier,
        energy_total_production = properties.total_production * sustained_multiplier * mega,
        energy_sustained = production * sustained_multiplier,
        energy_input_limit = properties.input_limit * mega,
        energy_output_limit = properties.output_limit * mega,
        energy_capacity = properties.capacity * mega,
        energy_storage = surface_data.storage.energy,
    }
end

--- Make an entity into an interface which players can not mine or damage
--- @param surface_index number Surface index
--- @param interface LuaEntity
--- @param interface_type ExpScenario_Vlayer.InterfaceType
--- @param player LuaPlayer?
local function register_interface(surface_index, interface, interface_type, player)
    local surface_data = get_surface_data(surface_index)
    local interfaces = surface_data.interfaces[interface_type]
    interfaces[#interfaces + 1] = interface
    interface.last_user = player
    interface.destructible = false
    interface.minable_flag = false
end

--- Create an interface which powers the electric network it is placed in
--- @param surface LuaSurface
--- @param position MapPosition
--- @param player LuaPlayer?
--- @return LuaEntity? # Nil when the interface does not fit
function Vlayer.create_energy_interface(surface, position, player)
    if not surface.can_place_entity{ name = interface_names.energy, position = position } then
        return nil
    end

    local interface = assert(surface.create_entity{ name = interface_names.energy, position = position, force = "neutral" })
    register_interface(surface.index, interface, "energy", player)
    interface.electric_interface_mode = defines.electric_interface_mode.solar_output
    interface.operable = false
    interface.electric_buffer_size = 0
    interface.power_production = 0
    interface.power_usage = 0
    interface.energy = 0
    return interface
end

--- Create an interface which outputs the statistics and stored items as signals
--- @param surface LuaSurface
--- @param position MapPosition
--- @param player LuaPlayer?
--- @return LuaEntity
function Vlayer.create_circuit_interface(surface, position, player)
    local interface = assert(surface.create_entity{ name = interface_names.circuit, position = position, force = "neutral" })
    register_interface(surface.index, interface, "circuit", player)
    interface.combinator_description = circuit_description
    return interface
end

--- Create an interface which stores every allowed item put into it
--- @param surface LuaSurface
--- @param position MapPosition
--- @param player LuaPlayer?
--- @return LuaEntity
function Vlayer.create_input_interface(surface, position, player)
    local interface = assert(surface.create_entity{ name = interface_names.storage_input, position = position, force = "neutral" })
    register_interface(surface.index, interface, "storage_input", player)
    -- A filter nothing can match stops robots filling it with anything
    interface.storage_filter = { name = "deconstruction-planner", quality = "normal" }
    return interface
end

--- Create an interface which takes stored items out to fulfil its requests
--- @param surface LuaSurface
--- @param position MapPosition
--- @param player LuaPlayer?
--- @return LuaEntity
function Vlayer.create_output_interface(surface, position, player)
    local interface = assert(surface.create_entity{ name = interface_names.storage_output, position = position, force = "neutral" })
    register_interface(surface.index, interface, "storage_output", player)
    return interface
end

--- Remove an interface, anything it holds is dropped in a chest next to it and stored energy is kept
--- @param interface LuaEntity
--- @return ExpScenario_Vlayer.InterfaceType
function Vlayer.remove_interface(interface)
    local surface_data = get_surface_data(interface.surface.index)
    local storage = surface_data.storage
    local interfaces = surface_data.interfaces
    local interface_type = assert(interface_types[interface.name], "Entity is not a vlayer interface: " .. interface.name)
    if interface_type == "storage_input" or interface_type == "storage_output" then
        ExpUtil.transfer_inventory_to_surface{
            inventory = assert(interface.get_inventory(defines.inventory.chest)),
            surface = interface.surface,
            name = "iron-chest",
            allow_creation = true,
        }
    elseif interface_type == "energy" then
        storage.energy = storage.energy + interface.energy
    end

    table.remove_element(interfaces[interface_type], interface)
    interface.destroy()
    return interface_type
end

--- Forget interfaces which no longer exist
--- @param interfaces LuaEntity[]
--- @return LuaEntity[]
local function prune_interfaces(interfaces)
    for index = #interfaces, 1, -1 do
        if not interfaces[index].valid then
            table.remove(interfaces, index)
        end
    end
    return interfaces
end

--- Store the contents of the input interfaces
local function handle_input_interfaces()
    for surface_index, surface_data in pairs(script_data) do
        local interfaces = prune_interfaces(surface_data.interfaces.storage_input)
        for _, interface in ipairs(interfaces) do
            local inventory = assert(interface.get_inventory(defines.inventory.chest))
            for _, item in pairs(inventory.get_contents()) do
                local name = item.name
                local count = item.count
                local quality = item.quality
                if allowed_items[name] then
                    Vlayer.insert_item(surface_index, name, count, quality_name_to_level[quality])
                    inventory.remove{ name = name, count = count, quality = quality }
                end
            end
        end
    end
end

--- Fill the requests of the output interfaces from storage
local function handle_output_interfaces()
    for surface_index, surface_data in pairs(script_data) do
        local interfaces = prune_interfaces(surface_data.interfaces.storage_output)
        for _, interface in ipairs(interfaces) do
            local inventory = assert(interface.get_inventory(defines.inventory.chest))
            local logistic_sections = assert(interface.get_logistic_sections())
            for _, section in ipairs(logistic_sections.sections) do
                for _, filter in pairs(section.filters) do
                    local filter_value = filter.value
                    if filter_value and filter_value.type == "item" then
                        local name = filter_value.name
                        local quality = filter_value.quality
                        local quality_level = quality_name_to_level[quality]
                        local count = surface_data.storage.items[name] and surface_data.storage.items[name][quality_level] or 0
                        local wanted = min(assert(filter.min) - inventory.get_item_count(name), count)
                        if wanted > 0 and inventory.can_insert{ name = name, count = wanted, quality = quality } then
                            local removed = Vlayer.remove_item(surface_index, name, wanted, quality_level)
                            if removed > 0 then
                                inventory.insert{ name = name, count = removed, quality = quality }
                            end
                        end
                    end
                end
            end
        end
    end
end

--- Allocate waiting items in proportion to the surface area that has become available
local function handle_unallocated()
    if config.unlimited_surface_area then return end
    for surface_index, surface_data in pairs(script_data) do
        local unallocated = surface_data.storage.unallocated
        local unallocated_area = 0
        for name, items in pairs(unallocated) do
            for _, count in pairs(items) do
                unallocated_area = unallocated_area + allowed_items[name].required_area * count
            end
        end
        if unallocated_area > 0 then
            local properties = surface_data.properties
            local surplus_area = properties.total_surface_area - properties.used_surface_area
            for name, items in pairs(unallocated) do
                for quality, count in pairs(items) do
                    local allocated = min(count, floor(count * surplus_area / unallocated_area))
                    if allocated > 0 then
                        unallocated[name][quality] = count - allocated
                        allocate_item(surface_index, name, allocated, quality)
                        count_unallocated_production(surface_index, name, -allocated, quality)
                    end
                end
            end
        end
    end
end

--- Set the signals of the circuit interfaces to the statistics and stored items
local function handle_circuit_interfaces()
    for surface_index, surface_data in pairs(script_data) do
        local interfaces = prune_interfaces(surface_data.interfaces.circuit)
        if #interfaces > 0 then
            local stats = Vlayer.get_statistics(surface_index)
            for _, interface in ipairs(interfaces) do
                local control = interface.get_or_create_control_behavior() --[[@as LuaConstantCombinatorControlBehavior]]
                if control.sections_count == 0 then
                    control.add_section()
                end
                
                -- Slots are cleared first because an item can not be set in two slots at once
                local section = assert(control.sections[1])
                for index = section.filters_count, 1, -1 do
                    section.clear_slot(index)
                end

                local index = 1
                for stat_name, signal_name in pairs(circuit_signals) do
                    local value = stats[stat_name] --[[@as number]]
                    if stat_name:find("energy") then
                        value = value / mega
                    elseif stat_name == "production_multiplier" then
                        value = value * 10000
                    end
                    section.set_slot(index, { value = { type = "virtual", name = signal_name, quality = "normal" }, min = floor(value) })
                    index = index + 1
                end

                for name, items in pairs(surface_data.storage.items) do
                    for quality, count in pairs(items) do
                        if count > 0 then
                            section.set_slot(index, { value = { type = "item", name = name, quality = quality_level_to_name[quality] }, min = count })
                            index = index + 1
                        end
                    end
                end
            end
        end
    end
end

--- Produce energy, share it between the energy interfaces, and burn fuel when storage runs low
local function handle_energy_interfaces()
    local update_mega = mega * update_tick_energy / 60
    for surface_index, surface_data in pairs(script_data) do
        local storage = surface_data.storage
        local properties = surface_data.properties

        local production = properties.production * update_mega
        storage.energy = storage.energy + floor(min(
            properties.input_limit * update_mega,
            production * get_production_multiplier(surface_index)
        )) 

        local interfaces = prune_interfaces(surface_data.interfaces.energy)
        local interfaces_count = #interfaces
        if interfaces_count > 0 then
            local available_energy = storage.energy
            for _, interface in ipairs(interfaces) do
                available_energy = available_energy + interface.energy
            end

            local discharge_rate = 2 * (production + properties.output_limit * mega) / interfaces_count
            local fill_to = min(discharge_rate, floor(available_energy / interfaces_count))
            for _, interface in ipairs(interfaces) do
                interface.electric_buffer_size = max(discharge_rate, interface.energy) -- A smaller buffer would lose energy
                local delta = fill_to - interface.energy
                storage.energy = storage.energy - delta
                interface.energy = interface.energy + delta
            end
        end

        local capacity = properties.capacity * mega
        if not config.unlimited_capacity and storage.energy > capacity then
            storage.energy = capacity
        end
    end
end

--- Since landfill value is changed, the vlayer needs to be recalculated, done by reapplying the placement
function Vlayer.recalculate_space()
    for surface_index, surface_data in pairs(script_data) do
        -- Unallocate
        local allocated_items = Vlayer.get_allocated_items(surface_index)
        local unallocated_items = Vlayer.get_unallocated_items(surface_index)
        for name, items in pairs(allocated_items) do
            for quality, count in pairs(items) do
                items[quality] = items[quality] + count
            end
        end
        -- Allocate
        local storage = surface_data.storage
        storage.items = {}
        storage.unallocated = {}
        storage.energy = 0
        for name, items in pairs(unallocated_items) do
            for quality, count in pairs(items) do
                Vlayer.insert_item(surface_index, name, count, quality)
            end
        end
    end
end

--- Recalculate the properties of the layer after a config change
local function on_config_updated(event)
    if event.feature_name == feature.name and event.path == "landfill_area" then
        allowed_items["landfill"].surface_area = event.new_value
        Vlayer.recalculate_space()
    end
end

--- Move items between the interfaces and storage
local function update_storage()
    handle_input_interfaces()
    handle_output_interfaces()
    handle_unallocated()
end

--- Update the signals and energy of the interfaces
local function update_energy()
    handle_circuit_interfaces()
    handle_energy_interfaces()
end

Vlayer.events[Feature.events.on_config_updated] = on_config_updated
Vlayer.on_nth_tick[update_tick_storage] = update_storage
Vlayer.on_nth_tick[update_tick_energy] = update_energy

return feature:guard(Vlayer)
