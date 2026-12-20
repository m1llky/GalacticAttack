dofile("scripts/game.lua")

local keys = {}
function key_down(key)
    return keys[key] == true
end

local function check(input, steps, expected)
    keys = input
    for _ = 1, steps do
        update(1 / 60)
    end
    assert(player.x == expected and player.y == 582,
           ("expected (%d,582), got (%g,%g)"):format(expected, player.x, player.y))
end

init()
check({}, 1, 484)
check({A=true}, 1, 477)
check({Right=true}, 1, 484)
check({D=true, Right=true}, 1, 491)
check({Left=true, D=true}, 10, 491)
check({Left=true}, 120, 70)
check({D=true}, 1, 77)
check({D=true}, 180, 898)
check({A=true, Left=true}, 1, 891)
init()
check({}, 1, 484)

local seed = 1729
math.randomseed(seed)
for i = 1, 5000 do
    keys = {A=math.random(2)==1, D=math.random(2)==1}
    update(1 / 60)
    assert(player.x >= 70 and player.x <= 898 and player.y == 582,
           ("seed=%d step=%d A=%s D=%s x=%g y=%g"):format(
               seed, i, tostring(keys.A), tostring(keys.D), player.x, player.y))
end
print("Player bounds: 5000 steps, seed=" .. seed)
