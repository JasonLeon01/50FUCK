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
    return scene:openAttrShop(actor, "{TOWER_SHOP}", "{TOWER_PRICE}", { ATK = 2, DEF = 4, HP = 400 }, ref, 0, "GOLD")
end

return Shop
