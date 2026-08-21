# 保护狗狗（Godot 4 / Web）

一个无需外部素材即可运行的休闲小游戏原型。画出护盾，挡住蜂群 10 秒即可过关。

## 运行

1. 用 Godot 4.x 打开本目录的 `project.godot`。
2. 点击“运行项目”（F6/F5 均可）。
3. 按住鼠标左键或触摸屏拖动，画出一条保护狗狗的线。

## 已实现

- 鼠标与触摸绘制护盾
- 墨水长度限制
- 蜜蜂寻路、边界与护盾反弹
- 三点生命、10 秒倒计时、胜负与重开
- 720×1280 竖屏自适应画面
- 所有图形均由 Godot 绘制，无第三方资源依赖

## 发布到 GitHub Pages

项目已经配置为导出到 `docs/index.html`，并通过 GitHub Actions 自动发布。
推送到 `knightdream/dog` 仓库的 `main` 分支后，访问
<https://knightdream.github.io/dog/> 即可。

重新导出网页：

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --export-release Web docs/index.html
```
