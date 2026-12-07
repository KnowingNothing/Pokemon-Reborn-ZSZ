# 零号站台美术素材

原创与重生市人物使用 [TV 角色转面图](../../expedition/illustrations/tv/) 中的赛璐璐原画。制作表按行记录角色身份，各行包含对白头像、正面、侧面与背面。六种林渡造型还配有侧向六张一组的走路、奔跑、招手和投掷手绘动作。构建器以每排统一的比例和地面基线裁切，让下蹲时的身体自然降低。其余朝向和演员使用分层的手臂、躯干与双腿来制作动作。泽罗、伊芙和露米共用 ZEL 的身体。

小智、另一条时间线的小智和玩家选择的林渡分别对应不同的图像。

小智、小霞、小刚、小光和莎莉娜的对白采用动画画面抠像。制作时先选角色所在区域，再按动画轮廓保留原帧颜色。部分地图转身也直接取自正片。年代较早的标清动画保留原素材的清晰度。立绘、行走图、对白镜头各自的来源见 [人物设定图](animation.json)、[对白原帧](stills.json) 和 [地图动作选帧](angles.json)。动画和角色归原权利人所有。[电视东京角色设定](https://www.tv-tokyo.co.jp/anime/pocketmonster/chara/) · [《XY&Z》动画角色](https://www.tv-tokyo.co.jp/anime/pokemon_xyz/chara/index.html) · [小学馆集英社制作的神奥特别篇新闻稿](https://prtimes.jp/main/html/rd/p/000000429.000002610.html)

探险模式共使用 113 个宝可梦及形态条目。模型按前、左、右、后四个方向离线渲染，使用分档光照与深色外轮廓。九个动作分别采样待机、走、跑、点攻、贯穿、范围技、受击、回应和闪避。有对应原始动画时采样模型动作，其余由骨骼或局部网格形变生成。地图、对白、伙伴手册的宝可梦使用同一套配色。PULSE 的束缚器和阿爸萨戮德的披巾随形态保留。模型及宝可梦角色归 Nintendo、Creatures、GAME FREAK 等原权利人所有。[模型来源和署名](https://github.com/Pokemon-3D-api/assets/tree/429de1288cea0d43f5b4f56305d2276e94239d65) · [图鉴插画来源](https://github.com/PokeAPI/sprites/tree/d7b009d97244ac1454f6ef44ed808ad5b9f8edab/sprites/pokemon/other/official-artwork)

地图人物保留手绘轮廓，沿逐帧轮廓的距离场估算浅浮雕。宝可梦使用约 26° 俯角的正交镜头。两者的当前姿势共用地面投影、左右入射光遮罩和场景色采样。草地和石板保留不同的反射色，雨地与神殿有沿脚底衰减的倒影。每个场景的低频色图来自玩家实际看到的地图绘画。招式的地面效果在持续时间内参与附近角色的照明。

## 在 Mac 上重建

正常运行已打包的游戏时，所有图片从应用内读取。首次从源码构建需要 macOS 14 或更高版本、Xcode 命令行工具、Node.js、npm、Google Chrome 和网络。可用 `CHROME_PATH` 指定 Chrome 可执行文件。

```sh
python3 tools/artstudio/build.py
./dev build --probe
```

构建器核对原始资源的 SHA-256，再用浏览器的 WebGL 离线渲染模型，用系统 Vision 或逐帧轮廓遮罩抠像。源文件和成品缓存保存在 `local/atelier`。运行时按方向保持脚底对齐，只加载当前画面需要的图像。原版《重生》继续使用发行包自己的美术资源。
