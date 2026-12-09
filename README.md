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
busted                           # テスト実行 (spec/*_spec.lua, src/をrequireパスに追加)
luacheck src spec script probe   # 静的解析 (.anm2 も対象)
```

※ Windowsのコマンドライン引数はANSIコードページで渡されるため、日本語を含むLuaコードは `luajit -e` ではなくUTF-8のファイルに書いて実行してください。

### AviUtl2への配置

```powershell
.\tools\deploy.ps1                # script\*.anm2, src\*.lua を Script\FontResizer\ へ配置
.\tools\deploy.ps1 -Probe         # 実機検証用スクリプト (probe\) を配置
.\tools\deploy.ps1 -Probe -Remove # 配置したファイルを削除
```

新しいスクリプトの追加や設定項目の変更を反映するには AviUtl2 の再起動が必要です。
