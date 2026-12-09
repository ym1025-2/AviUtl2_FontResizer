# AviUtl2_FontResizer
文字種毎にフォントサイズを変更するAviUtl2向けスクリプト

## 開発環境

AviUtl2のスクリプトはLuaJIT 2.1(Lua 5.1互換)で実行されるため、同じ系列の処理系でテスト・静的解析を行います。

### セットアップ (Windows)

```powershell
# LuaJIT 2.1 + LuaRocks (LUA_PATH, LUAROCKS_CONFIG等のユーザー環境変数も設定される)
winget install --id DEVCOM.LuaJIT -e

# 静的解析・テストツール (C拡張のビルドにgcc(MinGW)が必要)
luarocks install luacheck
luarocks install luasystem 0.3.0-2   # 0.4以降は古いMinGWでビルド不可のため固定
luarocks install busted
```

LuaRocksのツールは `%USERPROFILE%\.luarocks\bin` に入るので、ユーザー環境変数のPathに追加してください。

### コマンド

```powershell
busted                  # テスト実行 (spec/*_spec.lua, src/をrequireパスに追加)
luacheck src spec       # 静的解析
```

※ Windowsのコマンドライン引数はANSIコードページで渡されるため、日本語を含むLuaコードは `luajit -e` ではなくUTF-8のファイルに書いて実行してください。
