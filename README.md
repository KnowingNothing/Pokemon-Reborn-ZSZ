# Pokémon Reborn ZSZ

这个仓库维护《宝可梦 重生》19.5.43 的 Mac 开发工具、简中显示代码和后续玩法改动。它从你自己的游戏发行包导入原版脚本、地图及素材，在独立目录生成可运行的 Mac App。

## 第一次运行

准备一份可信的 [Pokémon Reborn Mac 发行包](https://www.rebornevo.com/pr/download/)，更新到 19.5.43。建议将项目放在文稿目录下。构建使用 macOS 自带的 Ruby 和 Apple 命令行工具提供的 Python 3、Git、codesign。已在 M2 上验证。

```sh
git clone https://github.com/KnowingNothing/Pokemon-Reborn-ZSZ.git
cd Pokemon-Reborn-ZSZ
./dev setup --app "/路径/Reborn.app"
./dev run
```

如果游戏位于 `~/Applications/宝可梦 重生.app`，直接运行 `./dev setup`。只需导入一次，已有 `local/` 时会拒绝覆盖。之后双击 **启动开发版.command** 就能重新构建并启动。开发版的存档位于 `~/Library/Application Support/Pokemon Reborn ZSZ Dev/`。请保持便携模式关闭。

**游戏语言取决于导入的版本。** 英文版可以直接使用。若安装包中已有配套的 `reborn_zh.dat` 和 `RebornHan.ttf`，构建器会启用简中补丁和对话原文查看功能。仓库不含字体和完整译文。导入程序跳过已有的第三方模组和用户存档。

## 在哪里维护代码

| 位置 | 用途 |
| --- | --- |
| [mods](mods/) | 新功能和 Ruby 模组。打包时复制到游戏的 `patch/Mods/` |
| [patches](patches/) | 对原版脚本、地图事件和文本的局部修改。按文件名顺序应用 |
| [dev](dev)、[tools](tools/) | 导入、构建、数据编译、存档隔离和实机测试 |
| `local/game/Scripts/` | 本机导入的 196 份原版脚本。战斗逻辑在 `Battle.rb`，地图循环在 `Scene_Map.rb`，数值在 `Reborn/` |
| `local/world/` | 895 份地图、地图索引、公共事件、系统数据和图块集。车站开场在 `Map051.json`，领取伙伴在 `Map039.json` |
| `local/zh/` | 配套简中词库，以地图和文本类别划分 |
| `build/` | 生成的 App、截图和测试日志 |

**Git 忽略 `local/` 和 `build/`。** 新增代码写在 `mods/`，必须改原版文件时按[补丁说明](patches/README.md)保存差异。构建器会在临时副本上应用补丁，识别数值表变动并调用游戏的编译方法。只修改本机原版副本的内容不会同步到 GitHub。

## 验证改动

| 命令 | 作用 |
| --- | --- |
| `./dev debug` | 启动调试模式 |
| `./dev build` | 生成 `build/宝可梦 重生 ZSZ 开发版.app` |
| `./dev check` | 校验地图、公共数据的序列化回读，以及已有简中词库 |
| `./dev build --probe` | 验证当前开场并生成 `build/probe.png` |
| `./dev test` | 在临时副本里改一行车站对白和招式「抓」的威力，启动游戏验证结果 |
| `./dev test --all-data --debug-test` | 额外检查 16 组玩法数据编译和调试入口 |

测试存档用完便移除。开场测试依赖地图 51，改掉开场事件后需要相应更新测试。只对可信的游戏包和补丁运行这些命令，地图事件和模组可以执行 Ruby 代码。

## 上游与分发

[制作组的游戏和脚本仓库是私有的](https://www.rebornevo.com/pr/development/records/community-cooperation-initiative-r111/)。本仓库没有收录原版游戏脚本、完整剧情或地图、素材、游戏安装包和联机服务器源码。

`engine` 是可选的 Git 子模块，固定到 Mac 发行包记录的 [mkxp-z 提交 3d0f53b](https://github.com/enumag/mkxp-z/commit/3d0f53b751f38ee3c886ccd78490b703793ed894)。运行 `git submodule update --init engine` 可获取引擎源码。默认构建复用发行包内的引擎二进制。修改引擎后需要单独编译。

引擎的许可只适用于其覆盖的内容。公开这个开发仓库不代表取得了原版游戏或素材的分发许可。
