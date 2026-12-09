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

-- ディレクトリ指定時に .anm2 も対象にする
include_files = { "**/*.lua", "**/*.anm2" }
exclude_files = { ".au2_spec/**", ".ref/**" }

files["spec/**/*_spec.lua"] = { std = "+busted" }

-- 設定項目 (--track@変数名 等) の変数
files["script/FontResizer.anm2"] = {
    read_globals = { "kanji", "hira", "kata", "latin", "num", "symbol", "other", "direct", "direct_rate" },
}
files["probe/FontResizer_probe.anm2"] = {
    read_globals = { "mode", "dolog" },
    globals = { "FontResizer_probe_last" },
}
