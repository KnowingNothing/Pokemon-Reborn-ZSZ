# 世界底图与数据

人间航图是游戏中的平行地球。横轴从西经 26 度向东环绕一周，纵轴从北极到南极。没有行政边界。重生市的海上入口、航线与神域的方位都是虚构的。游戏所示距离是两地标间的近似球面距离，不能用作航程、导航或海上安全参考。

**地形数据署名**　GEBCO Compilation Group (2025), [GEBCO 2025 Grid](https://doi.org/10.5285/37c52e96-24ea-67ce-e063-7086abc05f29)。采用 [GMT 的 GEBCO 6′ 像元配准数据](https://www.generic-mapping-tools.org/remote-datasets/earth-gebco.html)，原始网格由 GMT 平滑降采样。使用遵循 [GEBCO 的条件](https://www.gebco.net/data-products/gridded-bathymetry/terms-of-use)。配色、海岸描边、光照、云和游戏标记均为本项目的表达。渲染结果不表示 GEBCO 对本项目的认可。

earth.png 和 cloud.png 都由 tools/chart_earth.py 从数值数据和确定性的随机场绘制。只在重新绘图时需要 Python 3、netCDF4、numpy 和 Pillow。绘图输入 [earth_gebco_06m_p.grd](https://oceania.generic-mapping-tools.org/server/earth/earth_gebco/earth_gebco_06m_p.grd) 的 SHA-256 为 88045b5a43f8306230bfefe366c8728ee3253185d820168b1973e6af2995f4f2。游戏和普通构建都能离线运行。

神域星图 cosmos.png、四人肖像 house.png、泉州 ../atlas/17.png 和始源外庭 ../atlas/18.png 由内置图像生成工具制作。[原始提示词](PROMPTS.txt)逐幅记录。可通行道路、遭遇、对话和机关另有手工编排。阿尔宙斯和其他宝可梦图像仍从玩家本机的游戏读取。

## 维护新地点

在 ports.rb 中添加数据。人间传入经纬度，神域用 780 × 439 参考图上的位置。地图不会把未来占位点当成可以旅行的站点。激活条件保存在事件记录中，输入场景编号才会出现启程按钮。已访问的城市在街区图上继续按行动揭开道路。修改母表后运行 city-unit 和 world-test。地形与确认过的消息分离，日后新增地点无须重置旧档。
