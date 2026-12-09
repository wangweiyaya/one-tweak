# ONE NAS 上传 tweak（巨魔 / TrollFools 注入用）

给原版 ONE（iOS）加：

- 悬浮圆按钮（右上偏下），点开是原生设置面板
- 群晖 NAS 上传：地址 / 账号 / 密码 / 上传目录，参数存本地
- 「上传」按钮：把 App 沙盒里所有 mp4/mov 逐个传到
  `/home/Photos/PhotoLibrary/年/月`，成功后删除本地文件
- 上传记录：已上传的路径记在本地，重复点不会再传
- 「自动上传」开关（`nas_auto`）：App 启动时若开启且地址已填，自动弹出面板

## 一、编译出 dylib（不用 Mac）

1. 把本目录（`ios-tweak/`）推到一个 GitHub 仓库
2. 仓库 → Actions → `build-dylib` → Run workflow
3. 跑完在 **Artifacts** 里下载 `OneTweak-dylib`，解压得到 `OneTweak.dylib`

> 也可以在本机 Mac 上：`brew install ldid xz && git clone --recursive https://github.com/theos/theos ~/theos`
> 然后 `THEOS=~/theos make`

## 二、注入（TrollFools）

1. 巨魔环境打开 **TrollFools**
2. 选「ONE」（原版 App）
3. 注入 → 选择 `OneTweak.dylib` → 确认
4. 重新打开 ONE，等 2～3 秒，右侧出现蓝色 `⤓` 圆按钮

## 三、使用流程

1. 点悬浮 `⤓` → 面板自动扫描沙盒里的所有 mp4/mov
2. **点行勾选**（可多选），右上「全选」一键全勾
3. 点右上「**上传选中**」→ 逐个上传，状态栏显示进度
4. 上传成功的：本地文件**立即删除**释放空间，记录写入本地
5. 已上传的行右侧显示蓝色「**已上传**」，不再参与勾选
6. 右上「**记录**」查看全部上传过的视频（名称 / 大小 / 时间）

## 四、配置项（NSUserDefaults）

| key | 说明 |
|---|---|
| `nas_base` | `http://192.168.30.24:5000` |
| `nas_user` | `wei` |
| `nas_pass` | 密码 |
| `nas_dir` | 默认 `/home/Photos/PhotoLibrary` |
| `nas_auto` | 启动时自动弹面板（`1`/`0`） |

可以先在面板里加一个设置页填这些；当前版本为避免和原版 UI 冲突，配置走 NSUserDefaults，后续版本补图形设置。

## 五、已知限制

- 原版是 SwiftUI，没法稳定 hook 列表 cell，所以**点播列表里的「已上传」角标做不了**——角标只在面板里显示（右侧蓝色「已上传」）。Android 版是原生的，那边有角标和下载按钮
- 下载完成的触发用的是「打开面板时扫描沙盒」，不是实时事件；要实时可下一步 hook `NSFileManager` 或下载完成通知
- 上传走的是 FileStation（和网页端一致），需要账号有 `photo` 写入权限
