--[[-- Control - Mine Depletion
Marks mining drills for deconstruction when resources deplete
]]

local Async = require("modules/exp_util/async")
local Feature = require("modules/exp_scenario/features")

local feature, config = Feature.register("mine_depletion", {
    fluid = true, -- When true, checks for for fluid pipes when removing miners
    chest = true, -- When true, checks for for chest when removing miners
    beacon = true, -- When true, checks for for beacon when removing miners
})

local min = math.min
local max = math.max
local ceil = math.ceil
local floor = math.floor

--- Orders the deconstruction of an entity by its own force
local order_deconstruction_async =
    Async.register(function(entity)
        --- @cast entity LuaEntity
        entity.order_deconstruction(entity.force)
    end)

--- Reliability get the drop target of an entity
--- @param entity LuaEntity
--- @return LuaEntity?
local function get_drop_chest(entity)
    -- First check the direct drop target
    local target = entity.drop_target

    if target and (target.type == "container" or target.type == "logistic-container" or target.type == "infinity-container") then
        return target
    end

    -- Then check all entities at the drop position
    local entities = entity.surface.find_entities_filtered{
        position = entity.drop_position,
        type = { "container", "logistic-container", "infinity-container" },
    }

    return #entities > 0 and entities[1] or nil
end

--- Check if an entity should has checked performed
--- @param entity LuaEntity
--- @return boolean
local function prevent_deconstruction(entity)
    -- Already waiting to be deconstructed
    if not entity.valid or entity.to_be_deconstructed() then
        return true
    end

    -- Not minable, selectable, or deconstructive
    if not entity.minable_flag or not entity.prototype.selectable_in_game or entity.has_flag("not-deconstructable") then
        return true
    end

    -- Is connected to the circuit network
    local red_write_connection = entity.get_wire_connector(defines.wire_connector_id.circuit_red, false)
    local green_write_connection = entity.get_wire_connector(defines.wire_connector_id.circuit_green, false)
    if red_write_connection and red_write_connection.connection_count > 0
    or green_write_connection and green_write_connection.connection_count > 0 then
        return true
    end

    return false
end

--- Check if an output chest should be deconstructed
--- @param entity LuaEntity
local function try_deconstruct_output_chest(entity)
    if not config.chest then return end

    -- Get a valid chest as the target
    local target = get_drop_chest(entity)

    if not target or prevent_deconstruction(target) then return end

    -- Get all adjacent mining drills and inserters
    local target_position = target.position
    local entities = target.surface.find_entities_filtered{
        type = { "mining-drill", "inserter" },
        to_be_deconstructed = false,
        area = {
            left_top = { x = target_position.x - 1, y = target_position.y - 1 },
            right_bottom = { x = target_position.x + 1, y = target_position.y + 1 },
        },
    }

    -- Check if any other entity is using this chest
    for _, other in ipairs(entities) do
        if other ~= entity and get_drop_chest(other) == target then return end
    end

    -- Deconstruct the chest
    order_deconstruction_async:start_after(10, target)
end

--- Check if beacon should be deconstructed
--- @param entity LuaEntity
local function try_deconstruct_nearby_beacon(entity)
    if not config.beacon then return end

    -- Get a valid chest as the target
    local beacons = entity.get_beacons()

    -- if beacon is not supported
    if not beacons then return end

    for _, b in pairs(beacons) do
        if not prevent_deconstruction(b) then
            local r = b.get_beacon_effect_receivers()
            if #r == 1 and r[1] == entity then
                -- deconstruct the beacon
                order_deconstruction_async:start_after(10, b)
            end
        end
    end
end

--- Try to reconstruct fluid system
--- @param entity LuaEntity
local function try_reconstruct_fluid(entity)
    if not config.fluid then return end
    if entity.fluids_count == 0 then return end

    -- Build pipes if the miner used fluid
    local position = entity.position
    local pos_x = floor(position.x)
    local pos_y = floor(position.y)
    local surface = entity.surface
    local create_entity_param = { name = "entity-ghost", inner_name = "pipe", force = entity.force, position = { x = pos_x, y = pos_y } }
    local create_entity = surface.create_entity
    create_entity(create_entity_param)
    
    local fluidbox_neighbours = entity.fluidbox_neighbours
    if not fluidbox_neighbours then return end

    local points_placed = {
        [pos_x .. "," .. pos_y] = true
    }

    local half_tile_height = ceil(entity.tile_height / 2)
    local half_tile_width = ceil(entity.tile_width / 2)
    local max_restriction = {
        lx = pos_x - half_tile_width,
        ly = pos_y - half_tile_height,
        rx = pos_x + half_tile_width,
        ry = pos_y + half_tile_height,
    }

    -- points to origin
    for _, i in pairs(fluidbox_neighbours) do
        for _, e_n in pairs(i) do
            local p = e_n.position
            local p_x = floor(p.x)
            local p_y = floor(p.y)
            points_placed[p_x .. "," .. p_y] = true

            if (p_x == max_restriction.lx or p_x == max_restriction.rx)
            and (p_y ~= max_restriction.ly or p_y ~= max_restriction.ry) then
                create_entity_param.position.y = p_y

                for x = min(p_x, pos_x) + (p_x == max_restriction.lx and 1 or 0), max(p_x, pos_x) + (p_x == max_restriction.rx and -1 or 0) do
                    local pn = x .. "," .. p_y
                    if not points_placed[pn] then
                        points_placed[pn] = true
                        create_entity_param.position.x = x
                        create_entity(create_entity_param)
                    end
                end

                create_entity_param.position.x = pos_x

                for y = min(p_y, pos_y), max(p_y, pos_y) do
                    local pn = pos_x .. "," .. y
                    if not points_placed[pn] then
                        points_placed[pn] = true
                        create_entity_param.position.y = y
                        create_entity(create_entity_param)
                    end
                end

            else
                create_entity_param.position.x = pos_x

                for y = min(p_y, pos_y) + (p_y == max_restriction.ly and 1 or 0), max(p_y, pos_y) + (p_y == max_restriction.ry and -1 or 0) do
                    local pn = pos_x .. "," .. y
                    if not points_placed[pn] then
                        points_placed[pn] = true
                        create_entity_param.position.y = y
                        create_entity(create_entity_param)
                    end
                end

                create_entity_param.position.y = p_y

                for x = min(p_x, pos_x), max(p_x, pos_x) do
                    local pn = x .. "," .. p_y
                    if not points_placed[pn] then
                        points_placed[pn] = true
                        create_entity_param.position.x = x
                        create_entity(create_entity_param)
                    end
                end
            end
        end
    end
end

--- Check if a miner should be deconstructed
--- @param entity LuaEntity
local try_deconstruct_miner =
    Async.register(function(entity)
        --- @cast entity LuaEntity
        -- Check if the miner should be deconstructed
        if prevent_deconstruction(entity) then return end

        -- Check if there are any resources remaining for the miner
        if entity.status ~= defines.entity_status.no_minable_resources then
            local resources = entity.surface.find_entities_filtered{
                type = "resource",
                area = entity.mining_area,
            }

            for _, resource in ipairs(resources) do
                if resource.amount > 0 then return end
            end
        end

        -- Deconstruct the miner
        order_deconstruction_async:start_after(10, entity)

        -- Try handle the output chest, beacon, and fluid
        try_deconstruct_output_chest(entity)
        try_deconstruct_nearby_beacon(entity)
        try_reconstruct_fluid(entity)
    end)

local max_quality = ""

for _, q in pairs(prototypes.quality) do
    if not q.next then
        max_quality = q.name
    end
end

--- Get the max mining radius
local max_mining_radius = 0
for _, proto in pairs(prototypes.get_entity_filtered{ { filter = "type", type = "mining-drill" } }) do
    if proto.mining_drill_radius then
        max_mining_radius = math.max(
            assert(proto.get_mining_drill_radius(max_quality)),
            max_mining_radius
        )
    end
end

--- Try deconstruct a miner when its resources deplete
--- @param event EventData.on_resource_depleted
local function on_resource_depleted(event)
    local resource = event.entity

    if resource.prototype.infinite_resource then return end

    -- Find all mining drills within the area
    local position = resource.position
    local drills = resource.surface.find_entities_filtered{
        type = "mining-drill",
        area = {
            left_top = { x = position.x - max_mining_radius, y = position.y - max_mining_radius },
            right_bottom = { x = position.x + max_mining_radius, y = position.y + max_mining_radius },
        },
    }

    -- Check which could have reached this resource
    for _, drill in pairs(drills) do
        local radius = drill.prototype.mining_drill_radius
        local drill_position = drill.position
        local dx = math.abs(drill_position.x - position.x)
        local dy = math.abs(drill_position.y - position.y)
        if dx <= radius and dy <= radius then
            try_deconstruct_miner:start_after(10, drill)
        end
    end
end

local e = defines.events

return feature:guard{
    events = {
        [e.on_resource_depleted] = on_resource_depleted,
    },
}
