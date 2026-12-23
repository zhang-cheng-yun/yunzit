# yunzit

多 git 仓库项目的快照管理工具。
PS:只用来管理本地的仓库

把项目中所有独立 git 仓库在某个时刻的版本状态"打包"成一个快照，之后可以切入、切出；切入会尝试 stash 非忽略的未提交及未跟踪改动，切出时按恢复记录还原。异常或冲突时保留状态，不保证自动完成。

## 为什么需要它

一个大型项目如果被拆成几十个独立的 git 仓库（比如 Android SDK 用 `repo` 管理），会遇到这些问题：

- **切版本麻烦**：要切一整套环境，得逐个仓库 checkout 分支和 commit
- **本地改动容易丢**：切走前忘了备份，改动就没了
- **去掉调试改动也麻烦**：临时调试代码不想推远端，但要保留下来
- **快照不可复现**：记录分支名的清单，每次同步结果都不同

`yunzit` 用一个轻量的方式解决：**在项目根目录放一个 `.yunzit` 元数据目录，用它记录所有仓库的 commit 号，并提供切入/切出命令。**

## 特性

- **少依赖**：Bash 脚本，依赖 `git`、`find`、`awk`、`sha256sum`、`head`、`tail`、`od`、`sed`、`grep`、`mktemp` 等常见命令
- **不改变仓库结构**：只在项目根目录新增 `.yunzit/`，不动任何子仓库的 git 配置
- **快照精确记录**：记录完整 commit ID（SHA-1 为 40 位、SHA-256 为 64 位），不是分支名
- **切入保护**：先检查 Git 操作状态，再尝试 `git stash` 保存未忽略的未提交改动（含未跟踪文件）
- **恢复状态保护**：切出时核对恢复记录，恢复原分支、原 commit 和 stash 改动；异常时保留恢复入口
- **支持选择性管理**：快照里的每个仓可以手工标记 `ignore=1`，切入切出时跳过
- **归档可追溯**：切出的备份记录归档而不是删除
- **扫描策略**：找到外层仓库后不再递归扫描其内部；扫描耗时依具体目录和机器而异

## 安装

```bash
# 1. 放到 ~/bin
mkdir -p ~/bin
cp yunzit ~/bin/yunzit
chmod +x ~/bin/yunzit

# 2. 加入 PATH
echo 'export PATH="$HOME/bin:$PATH"' >> ~/.zshrc    # 或 ~/.bashrc
source ~/.zshrc

# 3. 验证
yunzit --version
```

或者用安装脚本：

```bash
./install.sh
```

## 快速开始

输入 `yunzit` 查看分类速查，`yunzit help` 查看操作示例、异常恢复和清理风险。

```bash
# 在项目根目录首次使用
yunzit init
yunzit csnap org    # org 是自定义快照名，只记录各仓的提交
yunzit list

# 日后需要验证 org 时
yunzit status
yunzit applysnap org
# 完成验证，另存验证期间的新改动后切出
yunzit outsnap
```

切出失败时先运行 `yunzit doctor`，不要删除恢复记录。`force-reset` 是永久清理，不是切出命令。

## 命令

| 命令 | 功能 |
|---|---|
| `yunzit init` | 初始化工作区 |
| `yunzit force-reset` | **不可撤销**：先预检，输入 `yes` 才恢复至各仓 HEAD 并清理未跟踪及忽略文件；`no` 取消。需要 Python 3 |
| `yunzit doctor` | 只读检查清单、仓库与恢复状态 |
| `yunzit rescan` | 重新扫描并原子更新清单，不改变已有快照 |
| `yunzit csnap <名称>` | 创建快照 |
| `yunzit list` | 列出快照 |
| `yunzit delsnap <名称>` | 删除快照 |
| `yunzit applysnap <名称>` | 切入快照 |
| `yunzit outsnap` | 切出快照 |
| `yunzit outsnap --retry-stash <仓库相对路径>` | 核对现场后重试单仓 stash 恢复 |
| `yunzit es [名称] [文件]` | 管理归档 |
| `yunzit status` | 查看各仓状态 |
| `yunzit root` | 输出根目录路径 |
| `yunzit in-workspace [--quiet]` | 判断当前目录是否在工作区内；内 `0`、外 `1`，`--quiet` 不输出判断结果 |
| `yunzit help` | 查看操作示例和故障处理 |
| `yunzit version` | 查看版本号 |
| `ycd` | 跳转到根目录（需配置） |

## 文档

- [设计文档](docs/DESIGN.md) — 设计背景、核心概念、命令设计原理、实现细节
- [使用文档](docs/USAGE.md) — 安装、快速开始、命令详解、工作流、FAQ

## 目录结构

```
<项目根>/
└─ .yunzit/
   ├─ map                       仓库清单
   ├─ status                    当前切入状态
   ├─ oh_snap/
   │  └─ <快照名>/
   │     ├─ info                快照记录（分支/commit/ignore）
   │     └─ great_old_ones-*    切入前的恢复计划及逐仓进度
   └─ Azathoth/
      └─ <快照名>/
         └─ great_old_ones-*    切出后归档
```

## 快照文件格式

`.yunzit/oh_snap/<名称>/info`：

```
序号|相对路径|分支|commit|改动文件数|ignore
1|build|main|5c129fecb43e72779b87d547427a0120cf2db71f|0|0
2|kernel|main|b36937d14e67a1c34ef3521fd2cefb35c7e4e7aa|0|1
```

最后一列 `ignore` 可手工编辑：`0`=管理，`1`=忽略。

## repo 工程与目录变化

扫描排除 `.repo` 管理树。遇到空 `.git` 占位目录时继续查找其下的真实仓库。`repo sync` 后可先用 `yunzit doctor` 查看变化，再运行 `yunzit rescan`。可在 `.yunzit/ignore` 中逐行写根相对目录（例如 `_release/`），运行 `rescan` 后对新快照生效。旧快照不会被重写。

## 已知限制

- 已在 Linux 上验证；macOS 尚未验证（Bash 脚本依赖常见 Unix 命令）
- 不支持嵌套 git 仓库（子模块不会被单独识别）
- 切入后是 detached HEAD（这是刻意设计，避免污染工作分支）
- 快照只记录 commit ID，不保存未提交改动内容；忽略文件不纳入 stash
- 切入前会拒绝正在进行的 merge/rebase/cherry-pick/revert 或未合并索引
- 活动恢复格式为 `recovery_format=3`；旧格式活动恢复记录不兼容，需先用旧版切出。摘要只检测意外改动，不是防篡改认证
- 遇到 stash 冲突后，只有核对并清理现场后才可使用 `outsnap --retry-stash <仓库相对路径>`

## 版本

脚本输出版本：**v0.2.0**（恢复安全修复尚未提升版本号）

## 许可证

内部工具。
