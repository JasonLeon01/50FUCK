local Shop = {}

function Shop.Open(scene, actor)
    local inst = scene:getGameInstance()
    local ref = {
        get = function () return inst:getVariable("ShopPrice") end,
        set = function (_, value)
            local count = inst:getVariable("V29") + 1
            inst:setVariable("V29", count)
            inst:setVariable("ShopPrice", value + count * 20)
        end
    }
    local floor = inst:getVariable("V2")
    local rank = actor and (floor >= 41 and 4 or floor >= 31 and 3 or floor >= 11 and 2 or 1)
        or inst:getVariable("V196")
    local attack = rank == 4 and 10 or rank == 3 and 8 or rank == 2 and 4 or 2
    return scene:openAttrShop(actor, "{TOWER_SHOP}", "{TOWER_PRICE}", { ATK = attack, DEF = attack * 2, HP = 150 + attack * 125 }, ref, 0, "GOLD")
end

return Shop
