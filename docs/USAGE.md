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
正在扫描 git 仓库（找到 .git 后不再深入其子目录）...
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

输出：

```
正在切入快照: baseline
备份记录: /home/user/my-project/.yunzit/oh_snap/baseline/great_old_ones-20261210-160000
----------------------------------------
   1. build                                    stash 已保存
   2. kernel                                   无改动
   3. uboot                                    无改动
   4. tools                                    无改动
----------------------------------------
[ok] 已切入快照: baseline
  切换仓库: 4 个
  备份记录: /home/user/my-project/.yunzit/oh_snap/baseline/great_old_ones-20261210-160000
切出: yunzit outsnap
```

### 步骤 4：切出（恢复原状）

```bash
yunzit outsnap
```

输出：

```
正在切出快照: baseline
依据记录: /home/user/my-project/.yunzit/oh_snap/baseline/great_old_ones-20261210-160000
----------------------------------------
   1. build                                    已恢复改动
   2. kernel                                   已恢复
   3. uboot                                    已恢复
   4. tools                                    已恢复
----------------------------------------
[ok] 已切出快照: baseline
  恢复仓库: 4 个
  归档位置: /home/user/my-project/.yunzit/Azathoth/baseline/great_old_ones-20261210-160000
```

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

- 扫描当前目录下所有 git 仓库（找到 `.git` 后不再深入其子目录）
- 创建 `.yunzit/` 目录
- 生成 `.yunzit/map`（第 1 行根目录，之后每行一个仓库路径）
- 创建空目录 `.yunzit/oh_snap/` 和 `.yunzit/Azathoth/`

**注意**：

- 当前目录已有 `.yunzit/` 时会报错，不会覆盖
- 找不到任何 git 仓库时报错退出
- 嵌套的 git 仓库（子模块）不会被单独识别

---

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
- 快照只记录 commit 号，**不保存未提交改动的内容**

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

**作用**：把整个工作区切换到某个快照记录的状态，同时完整备份当前状态。

**用法**：

```bash
yunzit applysnap <快照名称>
```

**处理流程**：

1. 检查当前是否已处于切入状态（是则报错）
2. 预检所有受管理仓。发现正在进行的 merge、rebase、cherry-pick、revert 或未合并索引时，切入会在改动任何仓之前退出。通过预检后，写入完整恢复计划和活动状态。
3. 对每个快照中 `ignore=0` 的仓库：
   - 记录当前分支和 commit
   - 有未提交改动 → `git stash` 保存（消息：`cy is coming <时间戳>`）
   - 切换到快照记录的 commit（detached HEAD）
4. 写入 `.yunzit/status` 记录状态

**重要特性**：

- **未提交改动会被自动 stash**，不会丢失（含未跟踪文件）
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
   - 用 `git stash apply --index` 恢复之前保存的暂存区与工作区改动
4. 所有仓恢复成功后，把备份文件归档到 `.yunzit/Azathoth/<快照名>/`
5. 清空 `.yunzit/status`

**说明**：

- 归档文件**不会自动删除**，可用 `yunzit es` 管理
- 完整切出后状态文件为空，可以再次切入其它快照
- 若存在新增改动、原分支移动或其他恢复失败，返回非零并保留状态；解除故障后可重试。
- `outsnap` 会先校验完整的恢复记录。当前格式带 `recovery_format=3`，旧活动记录无法用于切出。旧快照仍可用于新的切入。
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

### 3.10 `ycd`（可选命令）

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

### Q3: 切入时提示某仓 stash 失败

**可能原因**：

- 该仓有 stash 冲突
- 该仓是空仓库（没有任何 commit）
- 有未完成的 merge/rebase

**处理**：先检查是否保留了恢复状态；若有，核对对应仓库并完成 `yunzit outsnap` 后再重新切入。切入失败会尝试回滚，但异常中断或回滚失败时可能保留未完成记录。

### Q4: 切出后发现改动丢了

**检查顺序**：

1. 看 `git stash list` 里是否还有 `cy is coming` 开头的条目
2. 看 `.yunzit/Azathoth/<快照名>/` 下的归档文件，里面记录了 stash 的 sha
3. 核对恢复状态及 stash 后，必要时用 `git stash apply --index <sha>` 手工恢复

**注意**：如果切出过程中某仓恢复失败，会打印警告并继续处理其它仓。命令返回非零并保留恢复状态；请查看警告列表，不要盲目重复应用 stash。

### Q5: 如何删除 `.yunzit` 目录从头再来

```bash
# 如果当前处于切入状态，先切出
yunzit outsnap

# 删除元数据
rm -rf .yunzit

# 重新初始化
yunzit init
```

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
