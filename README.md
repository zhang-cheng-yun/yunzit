# yunzit

多 git 仓库项目的快照管理工具。
PS:只用来管理本地的仓库

把项目中所有独立 git 仓库在某个时刻的版本状态"打包"成一个快照，之后可以一键切入、切出，并自动备份和恢复未提交的改动。

## 为什么需要它

一个大型项目如果被拆成几十个独立的 git 仓库（比如 Android SDK 用 `repo` 管理），会遇到这些问题：

- **切版本麻烦**：要切一整套环境，得逐个仓库 checkout 分支和 commit
- **本地改动容易丢**：切走前忘了备份，改动就没了
- **去掉调试改动也麻烦**：临时调试代码不想推远端，但要保留下来
- **快照不可复现**：记录分支名的清单，每次同步结果都不同

`yunzit` 用一个轻量的方式解决：**在项目根目录放一个 `.yunzit` 元数据目录，用它记录所有仓库的 commit 号，并提供切入/切出命令。**

## 特性

- **零依赖**：纯 Bash，只用系统自带的 `git`/`find`/`awk`
- **不改变仓库结构**：只在项目根目录新增 `.yunzit/`，不动任何子仓库的 git 配置
- **快照精确可复现**：记录完整 40 位 commit sha1，不是分支名
- **自动备份**：切入前自动 `git stash` 保存未提交改动（含未跟踪文件）
- **自动恢复**：切出时恢复原分支、原 commit、原改动
- **支持选择性管理**：快照里的每个仓可以手工标记 `ignore=1`，切入切出时跳过
- **归档可追溯**：切出的备份记录归档而不是删除
- **扫描快**：找到 `.git` 就停止深入，4G 的目录几秒扫完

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

```bash
cd <你的多仓项目根目录>

# 初始化
yunzit init

# 创建快照
yunzit csnap v1.0

# 查看快照
yunzit list

# 切入快照（自动备份当前状态）
yunzit applysnap v1.0

# 切出（恢复切入前的状态）
yunzit outsnap
```

## 命令

| 命令 | 功能 |
|---|---|
| `yunzit init` | 初始化工作区 |
| `yunzit csnap <名称>` | 创建快照 |
| `yunzit list` | 列出快照 |
| `yunzit delsnap <名称>` | 删除快照 |
| `yunzit applysnap <名称>` | 切入快照 |
| `yunzit outsnap` | 切出快照 |
| `yunzit es [名称] [文件]` | 管理归档 |
| `yunzit status` | 查看各仓状态 |
| `yunzit root` | 输出根目录路径 |
| `yunzit help` | 完整帮助 |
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
   │     └─ great_old_ones-*    切入前备份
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

## 已知限制

- 只支持 Linux/macOS（Bash 脚本）
- 不支持嵌套 git 仓库（子模块不会被单独识别）
- 切入后是 detached HEAD（这是刻意设计，避免污染工作分支）
- 快照只记录 commit 号，不保存未提交改动的内容

## 版本

当前版本：**v0.2.0**

## 许可证

内部工具。
