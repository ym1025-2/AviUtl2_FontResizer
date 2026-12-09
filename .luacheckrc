-- luacheck設定 (AviUtl2のスクリプトはLuaJIT 2.1で実行される)
std = "luajit"
max_line_length = false

-- AviUtl2がスクリプトに提供するグローバル (.au2_spec/lua.txt「変数」「関数」参照)
read_globals = {
    "RGB", "HSV", "OR", "AND", "XOR", "SHIFT", "rotation",
    "mes", "rand", "rand1", "debug_print",
}
globals = {
    "obj",    -- obj.ox等はスクリプトから書き換える
    "global", -- スクリプト共用テーブル
}

files["spec/**/*_spec.lua"] = { std = "+busted" }
