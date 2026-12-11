# yunzit 设计文档

## 一、背景与问题

### 1.1 原始痛点

`isvp` 是一个 Android SDK 级别的大项目，使用 Google `repo` 工具管理 **24 个相互独立的 git 仓库**。

日常操作中的痛点：

1. **切版本极其麻烦**：要切换一整套环境，必须逐个仓库 checkout 分支和 commit
2. **本地改动容易丢**：切走前忘了备份，改动就淹没在 checkout 里
3. **快照不可复现**：`repo` 的 manifest 里写的是分支名（`master`），每次 sync 结果都不同
4. **调试改动不想入库**：临时的调试代码不想推到远端 Gerrit，但需要保留下来
5. **环境切换要等**：`repo sync` 串行拉 24 个仓，累计耗时约 95 分钟

### 1.2 已评估但未采用的方案

| 方案 | 结论 | 原因 |
|---|---|---|
| `repo manifest -r` 快照 | 不可用 | 清单与实际工作区脱节（18 vs 24），`kernel-5.10` 目录缺失导致命令崩溃 |
| `repo sync -d` | 不可用 | 按 manifest 的 `revision` 同步，会切走用户当前工作分支；且要求 commit 已在远端 |
| `repo sync --reference` 多工作区 | 部分可行 | 能共享 35G 对象池，但 `repo` 要求 commit 在远端存在，无法处理本地未推送的提交 |
| `git worktree` 手工方案 | 可行但繁琐 | 每个仓都要执行一次 `git worktree add`，用户体验差 |
| 第三方工具（`repoworktree` 等） | 未采用 | 均为个人项目，成熟度不足，用户不愿引入 |
| `git stash` + `repo forall` | 部分可行 | 无"切环境"概念，需手工管理 |

### 1.3 最终定位

开发一个**独立的轻量工具 `yunzit`**，核心思路：

- **不依赖任何第三方工具**，纯 Bash + git 原生功能
- **不改变现有仓库结构**，只在项目根目录新增一个 `.yunzit` 元数据目录
- **快照 = 一组仓库的 commit 号记录**，精确可复现
- **切入/切出 = 自动 stash + 切换 + 恢复**，全自动，用户不用进任何子目录

---

## 二、核心概念

| 概念 | 定义 |
|---|---|
| **工作区** | 包含 `.yunzit` 目录的项目根目录 |
| **仓库集合** | `init` 时扫描到的所有 git 仓库，记录在 `.yunzit/map` |
| **快照（snapshot）** | 某个时刻所有仓库的「分支 + commit 号」记录，存于 `.yunzit/oh_snap/<名称>/` |
| **切入（apply）** | 从当前状态切换到某个快照状态，切前自动备份 |
| **切出（out）** | 从快照状态恢复到切入前的状态 |
| **归档（Azathoth）** | 切出后保存的切入记录，可追溯，需手动清理 |
| **忽略（ignore）** | 快照中每个仓库的一个标志位，`0`=受管理，`1`=本快照跳过该仓 |

### 2.1 目录结构

```
<项目根>/
└─ .yunzit/                         元数据目录
   ├─ map                           仓库清单
   │                               第 1 行: 根目录绝对路径
   │                               其后每行: 一个 git 仓的相对路径
   │
   ├─ status                        状态文件
   │                               切入快照后记录 snap= 和 record=
   │                               切出后清空
   │
   ├─ oh_snap/                      快照存放目录
   │  └─ <快照名>/
   │     ├─ info                   快照内容
   │     └─ great_old_ones-<时间戳> 切入前的状态备份（切出时归档）
   │
   └─ Azathoth/                     归档目录
      └─ <快照名>/
         └─ great_old_ones-<时间戳> 已归档的切入记录
```

### 2.2 文件格式

#### `map` 文件

```
/home_c/cyzhang/isvp
build
prebuilt
internal/t23
opensource/kernel-4.4.94
proj/sdk-lv3
...
```

- 第 1 行：根目录绝对路径
- 第 2 行起：每个 git 仓相对于根目录的路径
- 由 `yunzit init` 自动生成，原则上不手工编辑

#### `info` 文件（快照内容）

```
# yunzit snapshot
#
# 仓库记录格式:
#   序号|相对路径|分支|commit|改动文件数|ignore
#
#   ignore 字段: 0 = 此仓在本快照中受管理（默认）
#                1 = 此仓在本快照中被忽略
#   该字段可在本文件中手动修改，供 applysnap/outsnap 使用。
#
name=v1.1.0
created=2026-12-10 15:36:25
root=/home_c/cyzhang/WorkPlace/SDK/test/Tassadar-CW080-1.1.0-20261120
yunzit_version=0.2.0
1|software/board/build|master|5c129fecb43e...|0|0
2|software/board/Ingenic-SDK/media|master|b36937d14e67...|0|0
```

字段说明：

| 列 | 字段 | 说明 |
|---|---|---|
| 1 | 序号 | 从 1 开始 |
| 2 | 相对路径 | 相对项目根目录 |
| 3 | 分支 | 抓取时的分支名；detached 时为 `(detached)` |
| 4 | commit | 完整 40 位 sha1 |
| 5 | 改动文件数 | 抓取时该仓的未提交文件数 |
| 6 | ignore | `0`/`1`，可手工修改 |

#### `great_old_ones-<时间戳>` 文件（切入备份）

```
# yunzit apply record
#
# 记录切入快照前每个仓的状态，供 outsnap 恢复使用。
# 仓库记录格式:
#   序号|相对路径|分支|commit|stash引用|stash的commit sha
#
#   stash引用: 有未提交改动时形如 stash@{0}；无改动时为 "-"
#   stash的commit sha: 用于可靠恢复，无改动时为 "-"
#
snapshot=v1.1.0
applied=2026-12-10 15:58:59
root=/home_c/cyzhang/isvp
stash_message=cy is coming 20261210-155859
1|build|main|b9a59f9...|stash@{0}|95a7cda...
2|prebuilt|master|2d32870...|-|-
```

#### `status` 文件

切入时：

```
snap=v1.1.0
applied=2026-12-10 16:00:00
record=/path/to/.yunzit/oh_snap/v1.1.0/great_old_ones-20261210-155859
```

切出后：文件为空。

---

## 三、命令设计

### 3.1 命令总览

| 命令 | 功能 | 状态 |
|---|---|---|
| `yunzit init` | 初始化工作区 | ✅ 已实现 |
| `yunzit csnap <名称>` | 创建快照 | ✅ 已实现 |
| `yunzit list` | 列出快照 | ✅ 已实现 |
| `yunzit delsnap <名称>` | 删除快照 | ✅ 已实现 |
| `yunzit applysnap <名称>` | 切入快照 | ✅ 已实现 |
| `yunzit outsnap` | 切出快照 | ✅ 已实现 |
| `yunzit es [名称] [文件]` | 查看/删除归档 | ✅ 已实现 |
| `yunzit status` | 查看各仓状态 | ✅ 已实现 |
| `yunzit root` | 输出根目录路径 | ✅ 已实现 |
| `yunzit help` | 完整帮助 | ✅ 已实现 |
| `ycd`（shell 函数） | 跳转到根目录 | ✅ 已实现 |

### 3.2 命令命名决策

| 曾用名 | 现名 | 原因 |
|---|---|---|
| `zit` | `yunzit` | 原名容易与其他工具撞名 |
| `snap` | `csnap` | 容易误敲；加 `c` 前缀表示 create |
| `del` | `delsnap` | 容易误敲；明确表示删除快照 |
| — | `applysnap` | 明确表示"切入快照" |
| — | `outsnap` | 明确表示"切出快照" |
| — | `es` | 简短易记，管理 Azathoth 归档 |

### 3.3 `init` 详细设计

**目标**：扫描当前目录下所有 git 仓库，建立 map。

**扫描算法**：

```bash
find . -name .git -prune -print
```

- `-name .git`：查找名为 `.git` 的条目（目录或文件）
- `-prune`：**命中后不进入该目录的子目录**——这是关键优化
- `-print`：输出命中的路径

**为什么用 `-prune`**：

大型项目（如 4.1G 的 SDK）目录极深。找到 `.git` 说明这是一个独立的 git 仓库，其内部一定有大量文件，继续遍历纯属浪费。剪枝后扫描 4.1G 目录只需几秒。

**副作用**：仓库内的子模块（nested repo）不会被单独识别，被视为外层仓库的一部分。这是有意的设计取舍。

**输出**：

- 打印根目录绝对路径
- 打印找到的 git 数量
- 逐个列出仓库的相对路径

### 3.4 `csnap` 详细设计

**目标**：记录所有仓库当前的「分支 + commit」，生成快照。

**流程**：

1. 读取 `map` 得到仓库列表和根目录
2. 检查快照是否已存在（存在则报错，不覆盖）
3. 创建 `.yunzit/oh_snap/<名称>/` 目录
4. 写入 `info` 文件头部（name/created/root/version + 格式注释）
5. **无条件遍历所有仓库**（不看 ignore，不看是否需要）：
   - 读取分支：`git rev-parse --abbrev-ref HEAD`
   - 读取 commit：`git rev-parse HEAD`
   - 统计未提交改动：`git status --porcelain | wc -l`
   - 写入 `info` 一行，ignore 字段默认填 `0`
6. 汇总输出

**重要设计点**：

- **抓取时无条件抓全部**：不做任何过滤。即使用户只关心部分仓库，也先全部记录。
- **ignore 是事后配置**：用户可以在生成 `info` 后手工编辑，把不关心的仓标为 `1`。这样"生成"和"筛选"解耦。
- **发现未提交改动只警告不报错**：快照记录的是 commit 号，未提交改动本来就不在快照范围内。提醒用户知晓即可，不阻断流程。
- **抓取不改动任何仓库**：只读操作，不 stash、不 checkout。

**名称安全校验**：

快照名称会拼进文件路径，必须拒绝路径穿越：

```bash
case "$name" in
  */*|*..*|.) err "快照名称不能包含 '/' 或 '..'"; return 1 ;;
esac
```

### 3.5 `applysnap` 详细设计（切入）

**目标**：把当前工作区切换到某个快照记录的状态，同时完整备份当前状态。

**前置检查**：

1. 当前目录必须在 yunzit 工作区内
2. 指定的快照必须存在
3. **当前不能已经处于切入状态**（防止嵌套切入导致备份丢失）

**流程（安全修订）**：

1. 获取工作区互斥锁，预检仓库、目标提交、路径及重复/重叠记录。
2. 创建带时间戳和 PID 的恢复文件，先写 `status`（记录相对路径），再修改任何仓库。
3. 每个受管理仓先写 `pending` 意图，必要时 stash（`-u`），记录原分支、原提交、stash SHA 和目标提交，再以 detached HEAD 切换；禁止覆盖忽略文件。
4. checkout 失败时调用与切出相同的恢复流程。若 stash 或日志操作结果不确定，则保留状态并停止，不报告回滚成功。
5. 全部成功后报告切入完成。恢复记录直到切出成功才归档。

**关键设计决策**：

| 决策 | 选择 | 理由 |
|---|---|---|
| 切入方式 | `git checkout --detach <sha>` | 快照记录的是精确 commit，不是分支。detached HEAD 不会占用分支名，也不会污染用户的工作分支 |
| stash 消息 | `cy is coming <时间戳>` | 用户指定格式，便于识别是 yunzit 自动生成的备份 |
| 是否包含未跟踪文件 | 是，用 `stash push -u` | 用户调试时经常新增文件，必须一并保存 |
| 同时记录 stash 引用和 sha | 是 | `stash@{N}` 编号会随新 stash 变化而失效；sha 是唯一不变标识 |
| 失败是否回滚 | 是 | 避免半新半旧的不一致状态 |
| 被忽略的仓 | 完全不碰 | 不 stash、不切换、不记录到 great_old_ones |

**关于 stash 恢复的技术细节**（实测发现）：

- `git stash pop <sha>` **不支持**，只能接受 `stash@{N}` 形式的引用
- `git stash apply --index <sha>` **支持**，可以直接用 commit sha 恢复
- 因此：恢复时必须用 `apply --index <sha>`，成功后再手动 `drop` 对应的 stash 条目

### 3.6 `outsnap` 详细设计（切出）

**目标**：从快照状态恢复到切入前的状态。

**前置检查**：

1. 当前目录必须在 yunzit 工作区内
2. `status` 文件必须存在且包含 `snap=` 记录
3. `record=` 指向的 great_old_ones 文件必须存在

**流程（安全修订）**：

1. 根据当前工作区、快照名和恢复文件名定位记录（兼容旧绝对路径记录）。
2. 跳过已有 `done` 标记的仓；校验仓库、提交和当前状态。
3. 若有新增改动或未知 HEAD，保留现场并拒绝恢复该仓。原分支必须仍指向原提交；不执行 `reset --hard`，也不静默退化为 detached HEAD。
4. 切回原分支或原 detached HEAD；恢复 stash 前写 `applying` 标记，使用 `git stash apply --index <sha>` 恢复暂存与未暂存层，成功后写 `done`，再尝试删除对应 stash。
5. 只要有仓失败，返回非零且保留恢复状态；可重试未完成仓，不重复恢复已完成仓。若存在没有对应完成记录的 `pending` 或 `applying`，需要人工核对，避免重复应用不确定的操作。
6. 所有仓恢复成功才复制记录到归档，再清空状态并删除原记录。

**为什么归档而不是删除**：

用户明确要求："恢复之后把这个 great_old_ones 放入 Azathoth 文件夹，按照其所属的快照进行归档，而不是删除"。

归档保留了"什么时间切入过哪个快照"的完整历史，便于事后追溯。

### 3.7 `es` 详细设计（归档管理）

**目标**：管理 `Azathoth/` 中的归档文件。

**三种模式**：

| 调用 | 行为 |
|---|---|
| `yunzit es` | 列出所有归档（快照名 + 归档文件名） |
| `yunzit es <快照名>` | 删除该快照的全部归档 |
| `yunzit es <快照名> <文件名>` | 删除单个归档文件，目录空了则一并删除 |
| `yunzit es --all` | 删除所有归档 |

**名称安全**：文件名同样禁止 `/` 和 `..`。

### 3.8 `list` / `status` / `root`

**`list`**：遍历 `oh_snap/` 子目录，读取每个 `info` 的 `created` 字段和仓库数，若某快照名等于 `status` 中的 `snap=`，标记 `← 当前已切入`。

**`status`**：
- 顶部显示当前是否处于切入状态
- 表格列出每个仓的分支、commit、改动数

**`root`**：只输出根目录绝对路径，供外部脚本使用（如 `ycd` 函数）。

设计原则：**`root` 只输出纯路径到 stdout，错误信息走 stderr**，这样 `$(yunzit root)` 才能安全捕获。

---

## 四、与 shell 的配合

### 4.1 问题

`ycd` 需要"跳转到 yunzit 根目录"，但**子进程无法改变父 shell 的工作目录**（Unix 进程模型限制）。

实测：

```
执行前 pwd: /home_c/cyzhang
  子进程 pwd: /tmp
执行后 pwd: /home_c/cyzhang   ← 父 shell 没变
```

### 4.2 解决方案：shell 函数

```bash
ycd() {
  local r
  r=$(yunzit root 2>/dev/null) || {
    printf "错误: 当前目录不在 yunzit 工作区内\n" >&2
    return 1
  }
  cd "$r" || return 1
  printf "已跳转到 yunzit 根目录: %s\n" "$r"
}
```

**职责划分**：

- `yunzit root`：负责"找根目录"的逻辑（工具侧，纯路径计算）
- `ycd`：负责"改目录"（shell 侧，必须在当前进程执行）

这样 `yunzit` 工具本身保持独立，不掺和任何 shell 状态；`ycd` 只是一个可选的便利函数。

### 4.3 可用性配置

工具要能直接敲 `yunzit`，需要三件事：

1. **文件可执行**：`chmod +x`，权限 `-rwxr-xr-x`
2. **shebang 声明解释器**：脚本第一行 `#!/bin/bash`
3. **所在目录在 PATH 中**：
   - `~/.zshrc`：`export PATH="$HOME/bin:$PATH"`
   - `~/.bashrc`：`export PATH="$HOME/bin:$PATH"`

---

## 五、实现细节

### 5.1 技术选型

| 项 | 选择 | 理由 |
|---|---|---|
| 语言 | Bash | 零依赖；Linux 自带；git 操作本就是命令行 |
| 依赖 | bash 4+, git, find, awk | 全部系统自带 |
| 文件形式 | 单文件脚本 | 部署简单，拷贝即用 |
| 配色 | ANSI 转义 | 区分 ok/warn/error |
| 交互 | 无（全部参数驱动） | 便于脚本化和自动化 |

### 5.2 代码结构

```
yunzit
├─ 常量定义（版本、目录名）
├─ 颜色与输出函数（info/ok/warn/err）
├─ 公共函数
│  ├─ find_yz_root          向上查找 .yunzit
│  ├─ map_file_of           map 路径计算
│  ├─ status_file_of        status 路径计算
│  ├─ archive_dir_of        归档目录路径计算
│  ├─ snap_dir_of           快照目录路径计算
│  ├─ read_map_repos        读取仓库列表
│  ├─ scan_git_repos        扫描最外层 git 仓库（根仓记为 .）
│  ├─ now_stamp             时间戳（含秒）
│  └─ now_tag               时间戳（文件名用）
├─ 命令实现
│  ├─ cmd_init
│  ├─ cmd_csnap
│  ├─ cmd_list
│  ├─ cmd_delsnap
│  ├─ cmd_applysnap
│  ├─ cmd_outsnap
│  ├─ cmd_es
│  ├─ cmd_status
│  └─ cmd_root
├─ 帮助文本
│  ├─ cmd_usage             简短用法（无参数时）
│  └─ cmd_help              完整说明（help 时）
└─ main                    命令分发
```

### 5.3 错误处理原则

| 场景 | 处理方式 | 退出码 |
|---|---|---|
| 快照名非法（含 `/` 或 `..`） | 报错退出 | 1 |
| 快照不存在（切/删时） | 报错退出 | 1 |
| 重复创建快照 | 报错退出 | 1 |
| 删除当前切入的快照 | 报错退出 | 1 |
| 重复切入 | 报错退出 | 1 |
| 未切入时执行 outsnap | 报错退出 | 1 |
| 抓快照时某仓有未提交改动 | 警告，继续 | 0 |
| 抓快照时仓库无效或为空仓 | 拒绝不完整快照 | 1 |
| 切入时某仓失败 | 尝试安全回滚，失败或不确定则保留状态 | 1 |
| 切出时某仓失败 | 保留状态，支持普通失败重试 | 1 |

### 5.4 兼容性处理

**旧格式 info（5 字段）**：

早期版本的 `info` 只有 5 个字段（无 ignore）。读取时用 `IFS='|' read -r idx rel branch sha dirty ignore`，当 ignore 为空时 `[ "$ignore" = "1" ]` 判断为假，等价于 `0`。已验证旧格式可正常切入切出。

---

## 六、版本历史

### v0.2.0（当前）

- 命令改名：`snap` → `csnap`，`del` → `delsnap`
- 新增 `applysnap`：快照切入
- 新增 `outsnap`：快照切出
- 新增 `es`：归档管理
- 新增 `.yunzit/status` 状态文件
- 新增 `.yunzit/Azathoth/` 归档目录
- `info` 增加 `ignore` 字段（可手工编辑）
- `list` 显示当前切入标记
- `status` 显示切入状态

### v0.1.0

- `init`：扫描 git 仓、生成 map
- `snap`：创建快照
- `list`：列出快照
- `del`：删除快照
- `status`：查看各仓状态
- `root`：输出根目录

---

## 七、已知限制与后续规划

### 7.1 已知限制

| 限制 | 说明 |
|---|---|
| 不支持嵌套 git 仓 | 扫描到外层仓即停止递归；不支持重叠仓库 |
| 切入用 detached HEAD | 切入后不在任何分支上，`git branch` 显示 `(no branch)` |
| stash 失败会阻断 | 若 stash 失败或结果不确定，保留恢复记录并停止，需人工核对 |
| 不保存未提交内容到快照 | 快照只记 commit 号，未提交改动不在快照里 |
| 无版本升级机制 | 改脚本需手工替换 |

### 7.2 后续可扩展方向

- `yunzit diff <快照A> <快照B>`：对比两个快照的差异
- `yunzit show <名称>`：查看某个快照的详细内容
- 切入失败时的更精细回滚策略
- 支持 `.yunzit/ignore` 全局忽略配置（区别于快照内的 ignore）

### 安全修订的使用注意事项

- 根仓使用前应在该仓的 `.git/info/exclude` 中加入 `.yunzit/`，确保在各个目标提交上都忽略元数据；目标提交不能跟踪元数据。旧版根仓清单错误记录为 `.git` 时，需要在无活动恢复状态时重新初始化。
- 修改命令使用 `.yunzit/.lock` 互斥目录；正常退出时释放。若进程被强杀，必须确认没有进程仍在操作后才能移除残留空锁目录。锁不约束外部 Git 命令。
- 普通仓库不可访问、索引锁等失败解除后可重试；已成功仓不会再次应用 stash。若日志显示 stash 结果不确定，不要盲目重试或删除记录，应先人工核对对应仓的索引、工作区和 stash。
- 快照仍是提交清单，并非独立备份；未实现 Git 引用保活及断电级持久化。重要改动仍应另有备份。未测试 macOS。
- 新建隐藏名称快照被拒绝，旧隐藏快照可列出。
