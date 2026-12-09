--[[
    FontResizer_core
    テキストを文字種ごとの倍率でサイズ変更した制御文字付きテキストに変換する。
    AviUtl2 の obj には依存しない (仕様: docs/SPEC.md 4章・7章)
]]

local byte, sub, find, format = string.byte, string.sub, string.find, string.format

local M = {}

M.CATEGORIES = { "kanji", "hira", "kata", "latin", "num", "symbol", "other" }

-- 判定は上から順に行う (例: U+3000 はひらがな(空白)、U+3005 は漢字を記号より先に判定)
local CATEGORY_RANGES = {
    { "kanji",  { 0x3005, 0x3007, 0x3400, 0x4DBF, 0x4E00, 0x9FFF, 0xF900, 0xFAFF, 0x20000, 0x3FFFF } },
    { "hira",   { 0x09, 0x09, 0x20, 0x20, 0x3000, 0x3000, 0x3041, 0x309F } },
    { "kata",   { 0x30A0, 0x30FF, 0x31F0, 0x31FF, 0xFF66, 0xFF9F } },
    { "latin",  { 0x41, 0x5A, 0x61, 0x7A, 0xC0, 0xD6, 0xD8, 0xF6, 0xF8, 0x24F, 0x1E00, 0x1EFF,
                  0xFF21, 0xFF3A, 0xFF41, 0xFF5A } },
    { "num",    { 0x30, 0x39, 0xFF10, 0xFF19 } },
    { "symbol", { 0x21, 0x7E, 0x3000, 0x303F, 0xFF01, 0xFF5E, 0xFF61, 0xFF65 } },
}

local LONG_VOWEL = { [0x30FC] = true, [0xFF70] = true }

-- 直前の文字と一体で表示される文字 (結合文字・異体字セレクタ等)。直前の文字と分割しない
local ATTACHED = {
    0x0300, 0x036F,     -- 結合用ダイアクリティカルマーク
    0x1AB0, 0x1AFF, 0x1DC0, 0x1DFF,
    0x200C, 0x200D,     -- ゼロ幅非接合子・接合子
    0x20D0, 0x20FF,     -- 記号用結合文字 (キーキャップ U+20E3 等)
    0x3099, 0x309A,     -- 結合用濁点・半濁点
    0xFE00, 0xFE0F,     -- 異体字セレクタ
    0xFE20, 0xFE2F,
    0x1F3FB, 0x1F3FF,   -- 絵文字の肌の色
    0xE0020, 0xE007F,   -- タグ文字 (旗の絵文字等)
    0xE0100, 0xE01EF,   -- 異体字セレクタ (IVS)
}
local ZWJ = 0x200D

local function in_ranges(cp, ranges)
    for i = 1, #ranges, 2 do
        if ranges[i] <= cp and cp <= ranges[i + 1] then
            return true
        end
    end
    return false
end

-- コードポイントの文字種を返す。長音は前後関係で決まるため "long" を返す
function M.classify(cp)
    if LONG_VOWEL[cp] then
        return "long"
    end
    for _, entry in ipairs(CATEGORY_RANGES) do
        if in_ranges(cp, entry[2]) then
            return entry[1]
        end
    end
    return "other"
end

-- s の i バイト目からUTF-8の1文字をデコードし、コードポイントとバイト数を返す。
-- 不正なバイト列は1バイトを1文字として扱う
local function decode(s, i)
    local c = byte(s, i)
    local len, cp
    if c < 0x80 then
        return c, 1
    elseif c >= 0xC2 and c <= 0xDF then
        len, cp = 2, c - 0xC0
    elseif c >= 0xE0 and c <= 0xEF then
        len, cp = 3, c - 0xE0
    elseif c >= 0xF0 and c <= 0xF4 then
        len, cp = 4, c - 0xF0
    else
        return c, 1
    end
    for k = 1, len - 1 do
        local cc = byte(s, i + k)
        if not cc or cc < 0x80 or cc > 0xBF then
            return c, 1
        end
        cp = cp * 64 + (cc - 0x80)
    end
    return cp, len
end

local function codepoints(s)
    local list = {}
    local i = 1
    while i <= #s do
        local cp, len = decode(s, i)
        list[#list + 1] = cp
        i = i + len
    end
    return list
end

-- 制御文字の終端位置を返す。制御文字でなければ nil
local function tag_end(text, i)
    if sub(text, i, i + 2) == "<//" then
        return select(2, find(text, "//>", i + 3, true)), "tag"
    elseif sub(text, i, i + 1) == "<?" then
        return select(2, find(text, "?>", i + 2, true)), "script"
    elseif find(sub(text, i + 1, i + 1), "^[s#@%$rwcpgt&/!]") then
        return find(text, ">", i + 1, true), nil
    end
    return nil
end

local function tag_kind(tag)
    if tag == "</>" then
        return "sep"
    end
    local head = sub(tag, 2, 2)
    if head == "!" then
        return "ruby"
    elseif head == "s" then
        return "size"
    elseif head == "&" then
        return "emoji"
    end
    return "tag"
end

--[[
    テキストをトークン列に分割する。各トークンは { kind = 種別, text = 元の文字列 [, cp = コードポイント] }
    kind: "char" / "newline" / "sep"(</>) / "ruby"(<!…>) / "size"(<s…>) / "emoji"(<&…>) / "script"(<?…?>) / "tag"(その他)
    結合文字等は直前の文字のトークンに含める (cp は先頭の文字)
]]
function M.tokenize(text)
    local tokens = {}
    local i, n = 1, #text
    local join_next = false     -- ZWJ の次の文字も直前の文字と一体にする
    while i <= n do
        local c = sub(text, i, i)
        local last, kind
        if c == "<" then
            last, kind = tag_end(text, i)
        end
        if last then
            local tag = sub(text, i, last)
            tokens[#tokens + 1] = { kind = kind or tag_kind(tag), text = tag }
            i = last + 1
        elseif c == "\n" or c == "\r" then
            tokens[#tokens + 1] = { kind = "newline", text = c }
            i = i + 1
        else
            local cp, len = decode(text, i)
            local ch = sub(text, i, i + len - 1)
            local prev = tokens[#tokens]
            if prev and (prev.kind == "char" or prev.kind == "emoji") and (join_next or in_ranges(cp, ATTACHED)) then
                prev.text = prev.text .. ch
                join_next = (cp == ZWJ)
            else
                tokens[#tokens + 1] = { kind = "char", text = ch, cp = cp }
                join_next = false
            end
            i = i + len
        end
        if last or c == "\n" or c == "\r" then
            join_next = false
        end
    end
    return tokens
end

local UNESCAPE = { n = "\n", t = "\t", r = "\r", ["\\"] = "\\" }

-- obj.getvalue() はエイリアスファイルと同じ形式でテキストを返す (改行が "\n" の2文字になる) ため元に戻す。
-- 未知の "\x" はそのまま残す
function M.unescape(text)
    return (text:gsub("\\(.)", function(c) return UNESCAPE[c] end))
end

function M.has_script(text)
    return find(text, "<?", 1, true) ~= nil
end

-- サイズを制御文字用の文字列にする (小数第3位まで、末尾の0は省く)
function M.format_size(size)
    local s = format("%.3f", size):gsub("0+$", ""):gsub("%.$", "")
    return s
end

-- サイズ指定 <s…> を解釈し、新しい現在サイズと出力する制御文字を返す。
-- 相対指定は挿入したサイズ指定と干渉しないよう絶対指定に書き換える
local function apply_size_tag(tag, cur, base)
    local inner = sub(tag, 3, -2)
    local param = inner:match("^[^,]*")
    local rest = sub(inner, #param + 1)
    local op, num = param:match("^%s*([%+%-%*]?)%s*(.-)%s*$")
    if num == "" and op == "" then
        return base, tag
    end
    local v = tonumber(num)
    if not v then
        return cur, tag
    end
    if op == "" then
        return v, tag
    end
    local new
    if op == "*" then
        new = cur * v
    elseif op == "+" then
        new = cur + v
    else
        new = cur - v
    end
    return new, "<s" .. M.format_size(new) .. rest .. ">"
end

--[[
    テキストを変換する。
    opts.size        : 基準サイズ (テキストオブジェクトのサイズ)
    opts.rates       : 文字種ごとの倍率 (1.0=等倍)。キーは M.CATEGORIES
    opts.direct      : 直接指定する文字を列挙した文字列
    opts.direct_rate : 直接指定の倍率
    戻り値: 変換後のテキスト, 表示が変わるか (false の場合は元のテキストを返す)
]]
function M.transform(text, opts)
    local base = opts.size
    local rates = opts.rates or {}
    local direct_rate = opts.direct_rate or 1
    local direct = {}
    for _, cp in ipairs(codepoints(opts.direct or "")) do
        direct[cp] = true
    end

    local tokens = M.tokenize(text)
    local out = {}
    local changed = false
    local cur = base                        -- 制御文字で指定された現在サイズ
    local emitted = M.format_size(base)     -- 出力上で有効なサイズ
    local prev_cat                          -- 長音の判定用

    local function category(tok)
        local cat
        if tok.kind == "emoji" then
            cat = "other"
        elseif direct[tok.cp] then
            cat = "direct"
        else
            cat = M.classify(tok.cp)
            if cat == "long" then
                cat = prev_cat or "kata"
            end
        end
        prev_cat = cat
        return cat
    end

    local function rate(cat)
        if cat == "direct" then
            return direct_rate
        end
        return rates[cat] or 1
    end

    local function emit(s)
        out[#out + 1] = s
    end

    local function emit_size(size)
        local s = M.format_size(size)
        if s ~= emitted then
            emit("<s" .. s .. ">")
            emitted = s
            changed = true
        end
    end

    local function emit_size_tag(tok)
        local tag
        cur, tag = apply_size_tag(tok.text, cur, base)
        emitted = M.format_size(cur)
        emit(tag)
    end

    local function is_glyph(tok)
        return tok.kind == "char" or tok.kind == "emoji"
    end

    -- 通常のブロック: 文字ごとにサイズを決める
    local function process_plain(first, last)
        for k = first, last do
            local tok = tokens[k]
            if tok.kind == "size" then
                emit_size_tag(tok)
            elseif is_glyph(tok) then
                local size = cur * rate(category(tok))
                if size > 0 then
                    emit_size(size)
                    emit(tok.text)
                else
                    changed = true
                end
            else
                emit(tok.text)
            end
        end
    end

    -- ふりがなブロック: 親文字の先頭の文字でブロック全体のサイズを決め、ブロック内には挿入しない (7.3)
    local function process_ruby(first, last, ruby_at)
        local visible = true
        local sized = false
        for k = first, last do
            local tok = tokens[k]
            if tok.kind == "size" then
                emit_size_tag(tok)
            elseif is_glyph(tok) then
                if k < ruby_at then
                    local cat = category(tok)
                    if not sized then
                        local size = cur * rate(cat)
                        visible = size > 0
                        if visible then
                            emit_size(size)
                        end
                        sized = true
                    end
                end
                if visible then
                    emit(tok.text)
                else
                    changed = true
                end
            elseif tok.kind ~= "ruby" or visible then
                emit(tok.text)
            end
        end
    end

    local i = 1
    while i <= #tokens do
        local kind = tokens[i].kind
        if kind == "sep" or kind == "newline" then
            emit(tokens[i].text)
            i = i + 1
        else
            local j, ruby_at = i, nil
            while j <= #tokens and tokens[j].kind ~= "sep" and tokens[j].kind ~= "newline" do
                if tokens[j].kind == "ruby" and not ruby_at then
                    ruby_at = j
                end
                j = j + 1
            end
            if ruby_at then
                process_ruby(i, j - 1, ruby_at)
            else
                process_plain(i, j - 1)
            end
            i = j
        end
    end

    if not changed then
        return text, false
    end
    return table.concat(out), true
end

return M
