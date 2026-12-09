local core = require("FontResizer_core")

local function cp(ch)
    return core.tokenize(ch)[1].cp
end

-- コードポイントをUTF-8の文字列にする
local function u(...)
    local s = {}
    for _, c in ipairs({ ... }) do
        if c < 0x80 then
            s[#s + 1] = string.char(c)
        elseif c < 0x800 then
            s[#s + 1] = string.char(0xC0 + math.floor(c / 0x40), 0x80 + c % 0x40)
        elseif c < 0x10000 then
            s[#s + 1] = string.char(0xE0 + math.floor(c / 0x1000), 0x80 + math.floor(c / 0x40) % 0x40, 0x80 + c % 0x40)
        else
            s[#s + 1] = string.char(0xF0 + math.floor(c / 0x40000), 0x80 + math.floor(c / 0x1000) % 0x40,
                0x80 + math.floor(c / 0x40) % 0x40, 0x80 + c % 0x40)
        end
    end
    return table.concat(s)
end

local function rates(t)
    local r = {}
    for _, cat in ipairs(core.CATEGORIES) do
        r[cat] = t[cat] or 1
    end
    return r
end

local function transform(text, r, extra)
    local opts = { size = 40, rates = rates(r or {}) }
    for k, v in pairs(extra or {}) do
        opts[k] = v
    end
    return core.transform(text, opts)
end

describe("classify", function()
    local cases = {
        kanji = { "漢", "字", "々", "〆", "〇", "𠮷", "﨑" },
        hira = { "あ", "ん", "ゝ", "ゞ", " ", "　", "\t" },
        kata = { "ア", "ン", "ヶ", "ㇰ", "ｱ", "ﾝ" },
        latin = { "A", "z", "Ａ", "ｚ", "é", "Ç", "ß", "ő", "ạ" },
        num = { "0", "9", "０", "９" },
        symbol = { "!", "~", "<", "、", "。", "「", "」", "！", "～", "｡", "･" },
        other = { "×", "÷", "α", "한", "😀", "©" },
        long = { "ー", "ｰ" },
    }
    for expected, chars in pairs(cases) do
        for _, ch in ipairs(chars) do
            it(ch .. " は " .. expected, function()
                assert.are.equal(expected, core.classify(cp(ch)))
            end)
        end
    end
end)

describe("tokenize", function()
    local function kinds(text)
        local t = {}
        for _, tok in ipairs(core.tokenize(text)) do
            t[#t + 1] = tok.kind .. ":" .. tok.text
        end
        return t
    end

    it("制御文字と文字を分ける", function()
        assert.are.same(
            { "char:あ", "size:<s32>", "tag:<#ff0000>", "char:A", "newline:\n", "sep:</>", "ruby:<!+>", "emoji:<&いいね>" },
            kinds("あ<s32><#ff0000>A\n</><!+><&いいね>"))
    end)

    it("コメントは改行や > を含めて1つの制御文字", function()
        assert.are.same({ "tag:<// a>b\nc //>", "char:x" }, kinds("<// a>b\nc //>x"))
    end)

    it("スクリプトを認識する", function()
        assert.are.same({ "script:<?mes('>')?>" }, kinds("<?mes('>')?>"))
    end)

    it("制御文字として成立しない < は通常文字", function()
        assert.are.same({ "char:<", "char:x", "char:>" }, kinds("<x>"))
        assert.are.same({ "char:<", "char:s", "char:1" }, kinds("<s1"))
    end)

    describe("直前の文字と一体で表示される文字", function()
        local function texts(text)
            local t = {}
            for _, tok in ipairs(core.tokenize(text)) do
                t[#t + 1] = tok.text
            end
            return t
        end

        it("異体字セレクタ (IVS) は漢字に含める", function()
            local toks = core.tokenize(u(0x845B, 0xE0100) .. "あ")
            assert.are.same({ u(0x845B, 0xE0100), "あ" }, texts(u(0x845B, 0xE0100) .. "あ"))
            assert.are.equal(0x845B, toks[1].cp)
        end)

        it("結合用濁点・結合用アクセントは直前の文字に含める", function()
            assert.are.same({ u(0x30AB, 0x3099) }, texts(u(0x30AB, 0x3099)))
            assert.are.same({ u(0x65, 0x301), "x" }, texts(u(0x65, 0x301) .. "x"))
        end)

        it("キーキャップ・肌の色・ZWJで繋がる絵文字は1文字", function()
            assert.are.same({ u(0x23, 0xFE0F, 0x20E3) }, texts(u(0x23, 0xFE0F, 0x20E3)))
            assert.are.same({ u(0x1F44D, 0x1F3FD) }, texts(u(0x1F44D, 0x1F3FD)))
            local family = u(0x1F468, 0x200D, 0x1F469, 0x200D, 0x1F467)
            assert.are.same({ family, "a" }, texts(family .. "a"))
        end)

        it("絵文字の制御文字の後の異体字セレクタも含める", function()
            assert.are.same({ "<&x>" .. u(0xFE0F) }, texts("<&x>" .. u(0xFE0F)))
        end)

        it("先頭や制御文字・改行の直後では単独の文字", function()
            assert.are.same({ u(0x3099), "<#red>", u(0x301), "\n", u(0xFE0F) },
                texts(u(0x3099) .. "<#red>" .. u(0x301) .. "\n" .. u(0xFE0F)))
        end)

        it("ZWJの後でも改行を挟めば繋げない", function()
            assert.are.same({ u(0x1F468, 0x200D), "\n", "a" }, texts(u(0x1F468, 0x200D) .. "\na"))
        end)
    end)

    it("不正なUTF-8は1バイトずつ文字にする", function()
        local toks = core.tokenize("\200a")
        assert.are.equal(2, #toks)
        assert.are.equal("a", toks[2].text)
    end)
end)

describe("unescape", function()
    it("\\n を改行に戻す", function()
        assert.are.equal("年齢確認のためログインして\nください", core.unescape("年齢確認のためログインして\\nください"))
    end)

    it("\\t, \\\\ を戻す", function()
        assert.are.equal("a\tb\\c", core.unescape("a\\tb\\\\c"))
    end)

    it("\\\\n は \\ と n", function()
        assert.are.equal("\\n", core.unescape("\\\\n"))
    end)

    it("未知のエスケープと末尾の \\ はそのまま", function()
        assert.are.equal("C:\\Users\\", core.unescape("C:\\Users\\"))
    end)
end)

describe("has_script", function()
    it("<? を含むか", function()
        assert.is_true(core.has_script("a<?mes('x')?>"))
        assert.is_false(core.has_script("a<s10>b"))
    end)
end)

describe("format_size", function()
    it("小数第3位までで末尾の0を省く", function()
        assert.are.equal("20", core.format_size(20))
        assert.are.equal("52.7", core.format_size(52.7))
        assert.are.equal("33.333", core.format_size(100 / 3))
        assert.are.equal("100", core.format_size(100))
    end)
end)

describe("transform", function()
    it("全て100%なら変更しない", function()
        local out, changed = transform("漢字とカナとABC123")
        assert.is_false(changed)
        assert.are.equal("漢字とカナとABC123", out)
    end)

    it("倍率が変わる箇所にだけサイズ指定を挿入する", function()
        local out, changed = transform("漢字とかな", { hira = 0.5 })
        assert.is_true(changed)
        assert.are.equal("漢字<s20>とかな", out)
    end)

    it("元のサイズに戻る箇所にもサイズ指定を挿入する", function()
        assert.are.equal("漢<s20>と<s40>字", (transform("漢と字", { hira = 0.5 })))
    end)

    it("文字種ごとに倍率を適用する", function()
        local out = transform("漢あアA1!α", {
            kanji = 1.5, hira = 0.5, kata = 0.75, latin = 1.25, num = 2, symbol = 0.25, other = 3,
        })
        assert.are.equal("<s60>漢<s20>あ<s30>ア<s50>A<s80>1<s10>!<s120>α", out)
    end)

    it("空白はひらがなの倍率", function()
        assert.are.equal("漢<s20> 　<s40>字", (transform("漢 　字", { hira = 0.5 })))
    end)

    it("長音は直前の文字と同じ倍率", function()
        assert.are.equal("<s20>カード<s40>漢", (transform("カード漢", { kata = 0.5 })))
        assert.are.equal("<s20>らー", (transform("らー", { hira = 0.5 })))
        assert.are.equal("漢ー", (transform("漢ー", { kata = 0.5 })))
    end)

    it("長音は制御文字・改行を飛ばして直前の文字を見る", function()
        assert.are.equal("<s20>あ<#ff0000>\nー", (transform("あ<#ff0000>\nー", { hira = 0.5 })))
    end)

    it("先頭の長音はカタカナ扱い", function()
        assert.are.equal("<s20>ー<s40>漢", (transform("ー漢", { kata = 0.5 })))
    end)

    it("直接指定は文字種より優先する", function()
        local out = transform("あいう", { hira = 0.5 }, { direct = "い", direct_rate = 2 })
        assert.are.equal("<s20>あ<s80>い<s20>う", out)
    end)

    it("直接指定した文字の後の長音は直接指定の倍率", function()
        local out = transform("アー", {}, { direct = "ア", direct_rate = 0.5 })
        assert.are.equal("<s20>アー", out)
    end)

    it("表示サイズが0の文字は出力しない", function()
        local out, changed = transform("漢あ字", { hira = 0 })
        assert.is_true(changed)
        assert.are.equal("漢字", out)
    end)

    it("結合文字等の前にはサイズ指定を挿入しない", function()
        local ivs = u(0x845B, 0xE0100)
        assert.are.equal("<s60>" .. ivs .. "<s40>あ", (transform(ivs .. "あ", { kanji = 1.5, other = 0.5 })))
        local ga = u(0x30AB, 0x3099)
        assert.are.equal("<s20>" .. ga, (transform(ga, { kata = 0.5 })))
        local keycap = u(0x23, 0xFE0F, 0x20E3)
        assert.are.equal("<s20>" .. keycap, (transform(keycap, { symbol = 0.5, other = 2 })))
    end)

    it("絵文字の制御文字はその他の倍率", function()
        assert.are.equal("漢<s20><&いいね>", (transform("漢<&いいね>", { other = 0.5 })))
    end)

    it("小数のサイズを出力する", function()
        assert.are.equal("<s30.5>あ", (transform("あ", { hira = 30.5 / 40 })))
    end)

    describe("サイズ指定 <s…>", function()
        it("絶対指定の後は指定サイズに倍率を掛ける", function()
            assert.are.equal("<s20>あ<s60><s30>い", (transform("あ<s60>い", { hira = 0.5 })))
        end)

        it("相対指定は絶対指定に書き換える", function()
            assert.are.equal("<s20>あ<s80><s40>い", (transform("あ<s*2>い", { hira = 0.5 })))
            assert.are.equal("<s20>あ<s50><s25>い", (transform("あ<s+10>い", { hira = 0.5 })))
            assert.are.equal("<s20>あ<s30><s15>い", (transform("あ<s-10>い", { hira = 0.5 })))
        end)

        it("フォント等の引数を残す", function()
            assert.are.equal("<s20>あ<s80,メイリオ,B><s40>い",
                (transform("あ<s*2,メイリオ,B>い", { hira = 0.5 })))
        end)

        it("<s> で基準サイズに戻る", function()
            assert.are.equal("<s20>あ<s60><s30>い<s><s20>う",
                (transform("あ<s60>い<s>う", { hira = 0.5 })))
        end)

        it("サイズ指定だけで表示が変わらなければ変更なし扱い", function()
            local out, changed = transform("あ<s*2>い")
            assert.is_false(changed)
            assert.are.equal("あ<s*2>い", out)
        end)
    end)

    describe("ふりがなブロック", function()
        it("親文字の先頭の文字の倍率でブロックの先頭にだけ挿入する", function()
            assert.are.equal("あ</><s60>漢字<!>かんじ</><s40>あ",
                (transform("あ</>漢字<!>かんじ</>あ", { kanji = 1.5 })))
        end)

        it("ルビ文字の倍率は使わない", function()
            local out, changed = transform("</>漢字<!>かんじ</>", { hira = 0.5 })
            assert.is_false(changed)
            assert.are.equal("</>漢字<!>かんじ</>", out)
        end)

        it("行頭から始まるブロック", function()
            assert.are.equal("<s20>お茶<!>おちゃ</><s40>漢",
                (transform("お茶<!>おちゃ</>漢", { hira = 0.5 })))
        end)

        it("改行でブロックが終わる", function()
            assert.are.equal("</><s60>漢<!>かん\n<s40>あ",
                (transform("</>漢<!>かん\nあ", { kanji = 1.5 })))
        end)

        it("親文字の先頭のサイズ指定の後に挿入する", function()
            assert.are.equal("</><s30><s45>漢<!>かん</>",
                (transform("</><s30>漢<!>かん</>", { kanji = 1.5 })))
        end)

        it("表示サイズが0なら文字とルビ指定を出力しない", function()
            assert.are.equal("あ</></>あ", (transform("あ</>漢字<!>かんじ</>あ", { kanji = 0 })))
        end)

        it("親文字の後ろの長音判定に親文字を使う", function()
            assert.are.equal("</><s20>カ<!>か</>ー", (transform("</>カ<!>か</>ー", { kata = 0.5 })))
        end)
    end)
end)
