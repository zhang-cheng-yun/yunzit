# yunzit 使用文档

`yunzit` 是一个用于管理**多 git 仓库项目**快照的工具。它能把项目中所有独立 git 仓库在某个时刻的版本状态"打包"成一个快照，之后可以一键切入、切出，并自动备份和恢复未提交的改动。

---

## 一、安装

### 1.1 前置条件

| 依赖 | 最低版本 | 检查命令 |
|---|---|---|
| bash | 4.0 | `bash --version` |
| git | 2.0 | `git --version` |
| find | coreutils 自带 | `find --version` |
| awk | 任意 | `awk --version` |

### 1.2 安装步骤

```bash
# 1. 把 yunzit 放到 ~/bin
mkdir -p ~/bin
cp yunzit ~/bin/yunzit
chmod +x ~/bin/yunzit

# 2. 把 ~/bin 加入 PATH
# zsh 用户：
echo 'export PATH="$HOME/bin:$PATH"' >> ~/.zshrc
source ~/.zshrc

# bash 用户：
echo 'export PATH="$HOME/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc

# 3. 验证
yunzit --version
```

期望输出：

```
yunzit v0.2.0
```

### 1.3 可选：安装 ycd 跳转命令

`ycd` 是一个 shell 函数，用于从任意子目录一键跳回 yunzit 根目录。

把下面内容加入 `~/.zshrc` 或 `~/.bashrc`：

```bash
# ===== yunzit: 跳转到根目录 =====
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

然后 `source ~/.zshrc`，之后就能用 `ycd`。

---

## 二、快速开始

在终端里输入 `yunzit` 查看按用途分组的命令速查。输入 `yunzit help`（或 `yunzit -h`、`yunzit --help`）查看从创建到切出的示例、异常处理和危险操作说明。`yunzit version` 显示版本号。

帮助里的 `org` 和下文的 `baseline` 都是自定义快照名。想回到切入前的状态，请用 `yunzit outsnap`；不要用会永久删除改动的 `yunzit force-reset`。

假设你有一个包含多个 git 仓库的项目：

```
my-project/
├─ build/              (git 仓库)
├─ kernel/             (git 仓库)
├─ uboot/              (git 仓库)
└─ tools/              (git 仓库)
```

### 步骤 1：初始化

```bash
cd my-project
yunzit init
```

输出：

```
正在扫描有效 Git 工作区（排除 .repo、.git、.yunzit）...
根目录: /home/user/my-project

----------------------------------------
[ok] yunzit 初始化完成
  根目录: /home/user/my-project
  元数据: /home/user/my-project/.yunzit
  地图文件: /home/user/my-project/.yunzit/map
  git 数量: 4 个
----------------------------------------
找到的 git 仓库:
   1. build
   2. kernel
   3. uboot
   4. tools
----------------------------------------
下一步: yunzit csnap <快照名称>
```

### 步骤 2：创建快照

```bash
yunzit csnap baseline
```

输出：

```
----------------------------------------
正在抓取快照: baseline
----------------------------------------
   1. build                                    main 5c129fecb4
   2. kernel                                   main b36937d14e
   3. uboot                                    main 431c7d6b0f
   4. tools                                    main 28c170d921
----------------------------------------
[ok] 快照完成: baseline
  位置:      /home/user/my-project/.yunzit/oh_snap/baseline
  记录仓库: 4 个
----------------------------------------
```

### 步骤 3：切换到快照

```bash
yunzit applysnap baseline
```

输出示例（未提交改动时，Git 自身也可能打印 stash 信息）：

```
Saved working directory and index state On main: cy is coming <时间戳>
[ok] 已切入快照: baseline
```

恢复记录路径保存在 `.yunzit/status` 中；具体进度以命令输出和记录文件为准。

### 步骤 4：切出（恢复原状）

```bash
yunzit outsnap
```

输出示例：

```
[ok] 已恢复: build
[ok] 已恢复: kernel
[ok] 已切出快照: baseline
```

恢复失败时会打印错误、返回非零并保留活动恢复状态。

---

## 三、命令详解

### 3.1 `yunzit init`

**作用**：在当前目录初始化 yunzit 工作区。

**用法**：

```bash
cd <项目根目录>
yunzit init
```

**行为**：

- 扫描当前目录下最外层 git 仓库（确认真实工作区根后才停止下探）
- 创建 `.yunzit/` 目录
- 生成 `.yunzit/map`（第 1 行根目录，之后每行一个仓库路径）
- 创建空目录 `.yunzit/oh_snap/` 和 `.yunzit/Azathoth/`

**注意**：

- 当前目录已有 `.yunzit/` 时会报错，不会覆盖
- 找不到任何 git 仓库时报错退出
- 嵌套的 git 仓库（子模块）不会被单独识别
- 空仓或清单中有失效仓库时，拒绝生成不完整快照

---

#### 更新清单与排查问题

- `yunzit doctor`：只读检查元数据、清单差异、HEAD、Git 操作、改动、锁及活动恢复记录。`+` 是新发现的仓，`-` 是清单中已不再扫描到的仓。改动只警告。发现锁时先退出；活动恢复、清单变化或异常返回非零。检查通过不等于任意快照都能切入。
- `yunzit rescan`：从工作区任意子目录运行，列出增删差异并替换清单。扫描失败、未找到有效仓或存在活动恢复状态时拒绝更新。不会改变已有快照和归档，也不执行 Git 切换。
- `.yunzit/ignore`：可选文件，每行一个相对于工作区根的目录（例如 `_release/` 或 `proj/tmp`），末尾 `/` 可省略。空行和开头为 `#` 的行跳过，空格按原样保留，不展开通配符。编辑后运行 `rescan`。这是扫描规则，不回溯修改已有快照中的 `ignore` 字段。
- 扫描不进入 `.repo`、`.git`、`.yunzit` 或符号链接目录。空 `.git` 仅告警并继续下探；无法识别的非空 Git 标记、无提交的仓库会阻止初始化或更新。不要删除 SDK 的 Git 管理数据。

### 3.2 `yunzit csnap <名称>`

**作用**：创建快照，记录所有仓库当前的分支和 commit。

**用法**：

```bash
yunzit csnap <快照名称>
```

**名称规则**：

- 不能包含 `/`（路径分隔符）
- 不能包含 `..`（路径穿越）
- 不能是 `.`
- 已存在同名快照时报错

**示例**：

```bash
yunzit csnap v1.1.0
yunzit csnap 20261210
yunzit csnap before-kernel-update
```

**输出文件**：`.yunzit/oh_snap/<名称>/info`

**信息**：

- 抓取时**无条件记录所有仓库**
- 某仓有未提交改动时会打印警告，但不影响快照生成
- 快照只记录 commit ID，**不保存未提交改动的内容**；未忽略的未提交内容只在切入时尝试 stash

---

### 3.3 `yunzit list`

**作用**：列出所有快照。

**用法**：

```bash
yunzit list
```

**输出示例**：

```
yunzit 根目录: /home/user/my-project
----------------------------------------
快照名称             创建时间          仓库数  状态
----------------------------------------
baseline                 2026-12-10 15:36:25   4
v1.1.0                   2026-12-10 16:10:00   4       ← 当前已切入
----------------------------------------
```

**说明**：

- 当前已切入的快照会标 `← 当前已切入`

---

### 3.4 `yunzit delsnap <名称>`

**作用**：删除指定快照。

**用法**：

```bash
yunzit delsnap <快照名称>
```

**注意**：

- 如果该快照正处于切入状态，会报错拒绝删除
- 需要先 `yunzit outsnap` 切出

---

### 3.5 `yunzit applysnap <名称>`（切入）

**作用**：把受管理仓切换到快照记录的提交；切入前预检 Git 操作状态，并尝试保存未忽略的未提交和未跟踪改动。这不是独立备份。

**用法**：

```bash
yunzit applysnap <快照名称>
```

**处理流程**：

1. 检查当前是否已处于切入状态（是则报错）
2. 在改动任何仓库前，预检所有受管理仓的 Git 操作状态、目标提交及记录路径。
3. 写入完整恢复计划及活动状态。
4. 对每个快照中未忽略的仓库，逐步记录进度；必要时 `git stash push -u`，再切到目标提交（detached HEAD）。

**重要特性**：

- 尝试 stash 未忽略的未提交改动和未跟踪文件；忽略文件不纳入，失败时保留恢复记录
- **切换失败时尝试回滚**；回滚不完整或结果不确定时保留恢复状态
- 被标为 `ignore=1` 的仓完全不被触碰

---

### 3.6 `yunzit outsnap`（切出）

**作用**：从快照状态恢复到切入前的状态。

**用法**：

```bash
yunzit outsnap
```

**处理流程**：

1. 读取 `.yunzit/status` 确认当前处于切入状态
2. 读取 `great_old_ones` 备份文件
3. 对每个仓库：
   - 恢复原分支和 commit
   - 用 `git stash apply --index` 恢复之前保存的暂存区与工作区改动；stash 删除失败时条目可能仍存在
4. 所有仓恢复成功后，把备份文件归档到 `.yunzit/Azathoth/<快照名>/`
5. 清空 `.yunzit/status`

**说明**：

- 归档文件**不会自动删除**，可用 `yunzit es` 管理
- 完整切出后状态文件为空，可以再次切入其它快照
- 若存在新增改动、原分支移动或其他恢复失败，返回非零并保留状态；解除故障后可重试。
- `outsnap` 会先校验完整的恢复记录。当前格式带 `recovery_format=3`，旧活动记录无法用于切出；旧快照 `info` 仍可用于新的切入。SHA-256 摘要能检测意外损坏和普通编辑，不是防篡改认证；另外会核对标为 `done` 的实际分支与 HEAD。
- 如果某个仓的 stash 应用结果不确定，普通切出会保留该仓的状态，继续处理其他仓。确认原分支和原提交仍在、索引与工作区没有上次应用留下的内容，并已备份和移走冲突文件后，可运行 `yunzit outsnap --retry-stash <仓库相对路径>`。仓库相对路径以 yunzit 工作区根为准。该命令仅重试指定仓。如还有待恢复仓，接着运行 `yunzit outsnap`。如果 stash 已部分应用，先人工核对并保存已恢复数据，再处理冲突。

---

### 3.7 `yunzit es [快照名] [文件名]`（归档管理）

**作用**：查看和管理 `Azathoth/` 中的归档记录。

**用法**：

```bash
# 列出所有归档
yunzit es

# 删除某个快照的全部归档
yunzit es <快照名>

# 删除某个快照的单个归档文件
yunzit es <快照名> <归档文件名>

# 删除全部归档
yunzit es --all
```

**列出示例**：

```
归档列表（/home/user/my-project/.yunzit/Azathoth）:
----------------------------------------
快照名称                 归档文件
----------------------------------------
baseline                     great_old_ones-20261210-160000
v1.1.0                       great_old_ones-20261210-163000
----------------------------------------
删除单个归档: yunzit es <快照名> <归档文件名>
删除整个快照的归档: yunzit es <快照名>
删除全部归档: yunzit es --all
```

---

### 3.8 `yunzit status`

**作用**：查看当前工作区所有仓库的状态。

**用法**：

```bash
yunzit status
```

**输出示例**：

```
当前状态: 已切入快照 baseline

仓库                                                分支                     commit       改动
----------------------------------------
build                                               (detached)               5c129fecb4   clean
kernel                                              (detached)               b36937d14e   clean
uboot                                               main                     431c7d6b0f   2
tools                                               main                     28c170d921   clean
----------------------------------------
共 4 个仓，1 个有未提交改动
```

**说明**：

- 顶部显示是否处于切入状态
- 「改动」列显示未提交文件数，`clean` 表示干净

---

### 3.9 `yunzit root`

**作用**：输出 yunzit 根目录的绝对路径。

**用法**：

```bash
yunzit root
```

**输出**：

```
/home/user/my-project
```

**用途**：

- 供 shell 函数或脚本使用，比如：

```bash
cd "$(yunzit root)"
```

- 错误信息走 stderr，不影响 `$(...)` 捕获路径

---

### 3.10 `yunzit in-workspace [--quiet]`

**作用**：判断当前目录是否在 yunzit 工作区内，不修改任何文件。与 `yunzit root` 使用同一规则：沿当前目录的实际路径向上查找最近的、不是符号链接的 `.yunzit` 目录。工作区根目录及其子目录都算在工作区内；此命令不验证元数据，也不判断当前 Git 仓是否受快照管理。

```bash
yunzit in-workspace                 # 显示判断结果；在工作区内时也显示根目录
if yunzit in-workspace --quiet; then
  echo '当前目录在 yunzit 工作区内'
fi
```

退出码：`0` 在工作区内，`1` 不在工作区内，`2` 参数错误（诊断仍输出到 stderr）。

---

### 3.11 `ycd`（可选命令）

**作用**：从任意子目录跳转到 yunzit 根目录。

**用法**：

```bash
# 在深层目录中
cd my-project/kernel/drivers/media
ycd
# => 已跳转到 yunzit 根目录: /home/user/my-project
```

**说明**：

- 需要按 1.3 节配置
- 不在 yunzit 工作区内时会报错，不改变当前目录

---

### 3.12 `yunzit force-reset`（不可撤销）

作用范围是当前工作区 `map` 中的所有仓，即使从子目录运行也一样。单个快照的 `ignore=1` 不控制此命令。运行 `yunzit force-reset`（需要 Python 3 和交互终端，不带参数）。先列出每仓暂存、未暂存、未跟踪、忽略项数量、待清理或跳过状态。数字按 Git 状态条目统计，同一文件可同时有两层改动，空目录也可能触发清理。

输入小写 `yes` 才执行，`no` 取消；其他输入重新询问。等待确认时 Ctrl+C 或 Ctrl+D 取消。无待清理仓时不询问。旧参数 `--yes` 和管道输入均被拒绝。确认后逐仓重新核对 HEAD、分支、索引、改动内容及清理范围。发生变化的仓跳过。预检会读取改动文件和待清理文件，大量构建产物可能需要较长时间。外部进程不受锁约束，清理期间请停止编译或编辑。

**先另行备份需要保留的内容。** 命令不建 stash，也不拉取、切换分支、移动 HEAD 或清空已有 stash。按各仓当前 HEAD 恢复索引和受跟踪文件，再清除未跟踪及忽略文件（包括本地配置、构建输出）。快照不能还原被丢弃的未提交内容。保护 `.yunzit` 和 `.repo`；不递归重置子模块或强删嵌套 Git 仓库。

有活动恢复状态或互斥锁时整次拒绝；仓库无效、HEAD 无效、索引锁、Git 操作未结束或管理路径被跟踪时跳过对应仓。执行失败后不会回滚已清理内容，也不会继续该仓的后续步骤。退出码 `0` 表示全部成功、无需清理或选择 no，`1` 表示 EOF、阻止执行、部分失败或跳过，`2` 表示非交互或参数错误，Ctrl+C 为 `130`。

---

## 四、核心工作流

### 4.1 场景一：在多个版本间切换

```bash
# 1. 为当前状态建个快照
yunzit csnap current

# 2. 切到旧版本
yunzit applysnap v1.0.0

# 3. 在旧版本上调试、测试...
#    （切入前的改动已备份；切入后新增的改动需要自行保存）

# 4. 回到自己的版本
yunzit outsnap
```

### 4.2 场景二：临时验证某个快照

```bash
# 切入
yunzit applysnap baseline

# 做一些验证
make test

# 切出（若有新增改动则拒绝，先自行保存或明确清理后再试）
yunzit outsnap
```

### 4.3 场景三：只管理部分仓库

**背景**：某个快照只想管理核心的几个仓，文档、测试工具不关心。

**步骤**：

```bash
# 1. 先正常创建快照
yunzit csnap v1.1.0

# 2. 编辑 info 文件，把不关心的仓标为 1
vim .yunzit/oh_snap/v1.1.0/info
```

`info` 内容原本是：

```
1|build|main|5c129fec...|0|0
2|kernel|main|b36937d1...|0|0
3|doc|main|431c7d6b...|0|0
4|test_suite|main|28c170d9...|0|0
```

把 `doc` 和 `test_suite` 的最后一列改成 `1`：

```
1|build|main|5c129fec...|0|0
2|kernel|main|b36937d1...|0|0
3|doc|main|431c7d6b...|0|1      ← 改为 1
4|test_suite|main|28c170d9...|0|1  ← 改为 1
```

**3. 之后切入该快照时，被忽略的仓不会被触碰：**

```bash
yunzit applysnap v1.1.0
# => doc 和 test_suite 显示 [忽略]，保持原样
```

**4. 切出时同样不处理它们：**

```bash
yunzit outsnap
# => 只恢复 build 和 kernel
```

### 4.4 场景四：查看切入历史

```bash
yunzit es
```

可以看到每个快照被切入过几次、在什么时间切入的。

---

## 五、文件格式说明

### 5.1 `.yunzit/map`

```
/home/user/my-project
build
kernel
uboot
tools
```

| 行 | 内容 |
|---|---|
| 第 1 行 | 项目根目录绝对路径 |
| 第 2 行起 | 每个 git 仓的相对路径 |

**不要手工编辑**（除非你知道在做什么）。

### 5.2 `.yunzit/oh_snap/<名称>/info`

```
# yunzit snapshot
#
# 仓库记录格式:
#   序号|相对路径|分支|commit|改动文件数|ignore
#
name=v1.1.0
created=2026-12-10 15:36:25
root=/home/user/my-project
yunzit_version=0.2.0
1|build|main|5c129fecb43e72779b87d547427a0120cf2db71f|0|0
2|kernel|main|b36937d14e67a1c34ef3521fd2cefb35c7e4e7aa|0|0
```

**ignore 字段可以手工编辑**：

- `0`（默认）：本快照管理此仓
- `1`：本快照忽略此仓（`applysnap`/`outsnap` 时跳过）

### 5.3 `.yunzit/oh_snap/<名称>/great_old_ones-<时间戳>`

切入前写入完整恢复计划。每条仓库记录依次记录相对路径、原分支完整引用（或 `(detached)`）、原提交、目标提交、恢复阶段和 stash SHA（无 stash 时为 `-`）。`end` 记录计划中的仓库数量，末行 SHA-256 校验此前所有内容。它能检测普通编辑或写入损坏，但不是防篡改认证：能修改记录的人也能重算摘要。归档前会复核已完成仓的原分支与 HEAD；stash 条目仍存在不代表未恢复（例如删除 stash 失败时）。

```
recovery_format=3
branch_format=full-ref
snapshot=v1.1.0
build|refs/heads/main|b9a59f9...|5c129fe...|ready|95a7cda...
end=1
sha256=<前面所有行的 SHA-256>
```

**不要手工编辑**，这是切出的依据。

### 5.4 `.yunzit/status`

切入快照后：

```
snap=v1.1.0
record=.yunzit/oh_snap/v1.1.0/great_old_ones-20261210-155859-12345
```

切出后：文件为空。

---

## 六、常见问题

### Q1: `yunzit` 命令找不到

**原因**：`~/bin` 不在 `PATH` 中，或终端没重新加载配置。

**解决**：

```bash
# 检查
echo $PATH | grep -o "$HOME/bin"

# 如果为空，加入 PATH
echo 'export PATH="$HOME/bin:$PATH"' >> ~/.zshrc   # zsh
echo 'export PATH="$HOME/bin:$PATH"' >> ~/.bashrc  # bash
source ~/.zshrc
```

### Q2: 切入后 `git branch` 显示 `(no branch)`

**这是正常的。** `yunzit` 切入时用 `git checkout --detach <sha>`，直接定位到 commit 而不是切分支。

**原因**：快照记录的是精确 commit，不是分支名。如果切到分支上，分支指向会变，反而"污染"了你的工作分支。

切出时会恢复原分支。

### Q3: 切入预检或 stash 失败

**可能原因**：

- merge/rebase/cherry-pick/revert 等操作正在进行，或索引有未合并条目。此时会在改动任何仓之前拒绝切入。
- 仓库或目标提交校验失败。
- `git stash` 失败，或 stash 后仍有改动。

**处理**：预检失败时按 Git 的操作流程完成或中止进行中的操作，再重试。先检查是否已经留下恢复状态；若有，按恢复记录核对，不要直接重新切入。切入失败会尝试回滚，但异常中断或回滚失败时可能保留恢复记录。

### Q4: 切出后发现改动丢了

**检查顺序**：

1. 先查看 `.yunzit/status` 和其指向的活动恢复记录；如果活动状态仍在，记录中的 stash SHA 及阶段可帮助定位。
2. `outsnap` 返回成功后，stash 仍可能因为删除失败而留在 `git stash list`；不要因此再次应用。
3. 仅在核对分支、HEAD、索引、工作区、恢复阶段和 stash 内容后，才手工执行 `git stash apply --index <sha>`。如果记录处于 `applying`，可在确认现场干净且冲突双方另有保存后使用 `yunzit outsnap --retry-stash <仓库相对路径>`。

**注意**：如果切出过程中某仓恢复失败，会打印警告并继续处理其它仓，返回非零并保留恢复状态。stash 条目仍存在不一定表示未恢复（可能是删除 stash 失败）；不要盲目重复应用。

### Q5: 仓库目录有变化，如何更新？

先执行 `yunzit doctor`，核对新增和移除的仓库，再执行 `yunzit rescan`。若存在活动恢复状态，先核对并完成恢复。不要为刷新清单而删除 `.yunzit`。

### Q6: 快照会占用多少空间

**几乎不占。** 快照只是文本文件，一个 24 仓项目的快照约 2KB。

真正的空间消耗是 git 本身的 objects（历史版本），那是本来就存在的。

### Q7: 支持 Windows 吗

**不支持。** `yunzit` 是 Bash 脚本，依赖 Linux/Unix 环境。Windows 用户需要在 WSL 或 Git Bash（不推荐，路径处理可能有问题）中运行。

---

## 七、卸载

```bash
# 1. 删除工具
rm ~/bin/yunzit

# 2. 清理 shell 配置（手工编辑）
vim ~/.zshrc    # 删除 PATH 行和 ycd 函数
vim ~/.bashrc   # 同上

# 3. 删除项目的元数据（可选）
rm -rf <项目根>/.yunzit
```

---

## 八、参考

- 设计文档：`DESIGN.md`
- 版本：v0.2.0
- 作者：cyzhang.Luke
