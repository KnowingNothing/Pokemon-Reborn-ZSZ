# 保存针对原版文件的修改

一般 Ruby 扩展放在 `mods/`。如果要改招式数据、地图事件等原始文件，使用仅包含改动部分的统一差异文件。构建器依文件名顺序把 `*.patch` 应用到临时副本，检查失败就停止。

例如，给尚无补丁的招式数据做改动，可以先在仓库根目录制作一份工作副本。

```sh
f=game/Scripts/Reborn/movetext.rb
mkdir -p build/edits
cp "local/$f" build/edits/movetext.rb
```

用编辑器修改 `build/edits/movetext.rb`，保留原换行格式。再执行以下命令。

```sh
diff -u -L "a/$f" -L "b/$f" "local/$f" build/edits/movetext.rb > patches/001-moves.patch
./dev build --probe
git diff --no-index /dev/null patches/001-moves.patch
```

`diff` 在发现差异时返回 1。确认补丁只包含必要的修改，再用 `git add patches/001-moves.patch` 加入版本控制。同一文件有先前补丁时，可对照已应用先前修改的版本制作下一份差异，或合并为一份补丁。

允许的路径为 `game/boot.rb`、`game/Scripts/` 下的 Ruby 文件和 `world/`、`zh/` 下的 JSON 文件。不要带上 `local/` 前缀。针对 `zh/` 的补丁需要本机有对应词库。请勿提交原始素材、整份地图或无权分发的内容。
