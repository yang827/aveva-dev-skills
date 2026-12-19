<p align="center">
  <img src="assets/banner.jpg" alt="AVEVA Dev Skills Banner" width="100%" />
</p>

# AVEVA Dev Skills 🚀

[English](README.md) | [简体中文](README_zh.md) | [实测基准 (Evals)](EVALS_zh.md) | [变更日志 (Changelog)](CHANGELOG.md)

[![Agent Skills Standard](https://img.shields.io/badge/Standard-Agent%20Skills-blue?style=flat-square)](https://agentskills.io)
[![Release: v0.7.1](https://img.shields.io/badge/Release-v0.7.1-informational?style=flat-square)](https://github.com/yang827/aveva-dev-skills/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg?style=flat-square)](LICENSE)
[![Compatible with OpenCode](https://img.shields.io/badge/Compatible-OpenCode-purple?style=flat-square)](https://opencode.ai)
[![Compatible with Claude Code](https://img.shields.io/badge/Compatible-Claude%20Code-orange?style=flat-square)](https://claude.ai)
[![Compatible with Antigravity](https://img.shields.io/badge/Compatible-Antigravity-4285F4?style=flat-square)](https://deepmind.google)
[![Compatible with Cline](https://img.shields.io/badge/Compatible-Cline%20%2F%20Roo%20Code-brightgreen?style=flat-square)](https://github.com/cline/cline)
[![Compatible with DeepSeek Harness](https://img.shields.io/badge/Compatible-DeepSeek%20Harness-4D6BFE?style=flat-square)](https://github.com/deepseek-ai/deepseek-harness)

**AVEVA Dev Skills** 是专为 AI 编程智能体（AI Coding Agents）打造的 **AVEVA Marine 与 AVEVA PDMS 二次开发工程知识库与专业技能套件**。

本项目遵循开放的 **[Agent Skills 规范](https://agentskills.io)**，采用 **渐进式披露（Progressive Disclosure）** 架构设计：智能体在初始化时仅加载高维心智模型与索引，在具体编码时按需读取深层章节与 API 参考手册。

涵盖 AVEVA 二次开发的核心技术支柱，本项目将工程知识解耦为四个专业技能包，既可作为整套开发套件引入，也可按实际开发场景按需装载：
1. **.NET / C# 现代托管插件开发与架构体系** (`aveva-dev-dotnet`)
2. **PML 传统脚本、面向对象运行时与界面自动化** (`aveva-dev-pml`)
3. **DABACON 数据库体系、构件 Schema 与伪属性导航** (`aveva-data-model`)
4. **PML 单元测试套件 — 编写、评审与离线一致性门禁** (`aveva-pml-testing`)

---

## 📦 技能模块概览 (Skills in this Suite)

### 场景一：`aveva-dev-dotnet` — .NET 二次开发与架构体系
> 路径: [`skills/aveva-dev-dotnet/`](skills/aveva-dev-dotnet/SKILL.md)  
> 覆盖规模: 10 大核心章节 + 4 部全量 API 手册 (~1,822 页工程文档浓缩)  
> 适用场景: 现代 C# 插件、CAF 停靠面板、Dabacon 实体数据库访问、PMLNet 跨语言桥接、造船原生工艺建模（marAPI / Planar）。

* **CAF 微内核应用框架**: `IAddin` 插件生命周期、`ServiceManager` 服务检索、`WindowManager` 吸附窗口管理、`Command` 与 UIC 声明式解耦。
* **Dabacon 对象数据库**: `DbElement` 指针值语义、STA 单线程调度防卫、伪属性矩阵（`PseudoAttribute`）、事务与变更监听（`DbEvents`）。
* **PMLNet 跨语言桥接**: `[PMLNetCallable]` 五大铁律、类型安全映射、事件双向总线、WinForms/WPF 控件内嵌。
* **Marine 领域对象 (marAPI)**: 非托管资源确定性释放（`IDisposable` 与 `using` 规程）、`MarDataBase` 构件准则查询、Vitesse Python 引擎打通。
* **平面分段参数化建模 (Planar)**: `PanelStatement` 语句体系、板架轮廓修剪、型材端切、开孔补强与数控下料制造特征。
* **配套文件**: [速查字典 (glossary.md)](skills/aveva-dev-dotnet/glossary.md) · [工程模式 (patterns.md)](skills/aveva-dev-dotnet/patterns.md) · [排错手册 (cheatsheet.md)](skills/aveva-dev-dotnet/cheatsheet.md) · [全量 API 参考 (references/)](skills/aveva-dev-dotnet/references/)。

---

### 场景二：`aveva-dev-pml` — PML 宏、面向对象编程与界面自动化
> 路径: [`skills/aveva-dev-pml/`](skills/aveva-dev-pml/SKILL.md)  
> 覆盖规模: 20 大系统章节 + 80 种 SCRM 系统对象速查 + 6,075 个官方源码快照 + 双语法门禁 (Tree-sitter + PML Studio 1.1)  
> 适用场景: PML 1 批处理宏、PML 2 面向对象与函数、GUI 表单布局、Event Driven Graphics (EDG) 交互、Marine Drafting 出图自动化。

* **双架构范式 (PML 1 vs PML 2)**: 命令行批处理宏（`.mac`）与现代面向对象运行时（`.pmlfnc`, `.pmlobj`, `.pmlfrm`）严格分工。
* **PMLLIB 模块检索规范**: 文件命名全小写契约、`pml rehash all` 符号表重建、`pml reload form` 热重载。
* **结构化循环与控制流**: PML 严禁使用 `while` 语法，全面规范 `DO ... BREAK IF` 与 `VALUES`/`INDEX` 迭代器。
* **DABACON 数据检索管道**: `DBREF` 引用语义、`COLLECTION` 查询引擎、表达式过滤器与事务撤销（`MARK`/`UNDO`）。
* **GUI 界面与交互系统**: 现代表单生命周期、全套 Gadget 布局器、Event Driven Graphics (EDG) 异步拾取交互。
* **Marine Drafting 出图自动化**: `MarDrafting` 单文档接口（SDI）控制、图纸坐标投影、文字与尺寸标注自动化。
* **离线语法门禁与即时校验 (Tree-sitter)**: 内置完全独立的离线语法检查工具包（`tools/pml-parse/`），零外部依赖（无须 Node.js、编译器或网络）；在官方 6,075 个 PMLLIB 源码文件上实测达成 **94.02%** 无错解析率；提供生成后必须通过的 **0-FAIL** 语法门禁脚本（`parse-pml.ps1`）。传入 `-Studio` 可直接透传至下方 PML Studio 1.1 AST 检查器。
* **官方 AVEVA PML Studio 1.1 AST 门禁（自包含）**: 命令行封装（`tools/pml-studio/check-pml.ps1`，x86 .NET Framework 4.x），内置 `Aveva.Pml.dll`、`Irony.dll` 与互操作依赖——**无需安装 Studio**（可选通过 `-StudioPath` / `PML_STUDIO_HOME` 覆盖）。输出 1-based `line:column` 的 `ERROR` / `WARNING` / `INFO` 诊断，支持 `-ErrorsOnly`、`-Strict`、`-Info`、`-Json`、`-PmlLib`、`-Out`，附带 21 项断言自检。由于 Studio 1.1 语法对旧版 PML 存在覆盖缺口（如 `VAR !x EVAL ...`、`linklabel`、部分表单 `return` 场景），应将其报错视为人工核查提示而非旧语法无效的自动结论。
* **官方源码代码图谱**: 预置全量 6,075 个 PMLLIB 源码的结构图谱（`graph/pml-graph.tsv.gz`，69,459 个节点 / 218,280 条边），可直接回答"谁调用了这个函数""这个控件回调进了哪个方法""哪些代码触达这个 CDB 元素"，全局调用解析率 **99.76%**；由 `tools/pml-graph/` 基于同一套零依赖 tree-sitter 底座构建。
* **配套文件**: [速查字典 (glossary.md)](skills/aveva-dev-pml/glossary.md) · [八大生产级设计模式 (patterns.md)](skills/aveva-dev-pml/patterns.md) · [诊断决策树 (cheatsheet.md)](skills/aveva-dev-pml/cheatsheet.md) · [官方源码索引与成例 (references/)](skills/aveva-dev-pml/references/pmllib-idioms.md) · [离线语法校验工具 (tools/pml-parse/)](skills/aveva-dev-pml/tools/pml-parse/README.md) · [PML Studio 1.1 AST 门禁 (tools/pml-studio/)](skills/aveva-dev-pml/tools/pml-studio/README.md) · [代码图谱工具 (tools/pml-graph/)](skills/aveva-dev-pml/tools/pml-graph/README.md)。

---

### 场景三：`aveva-data-model` — DABACON 数据库模型、层级体系与属性导航
> 路径: [`skills/aveva-data-model/`](skills/aveva-data-model/SKILL.md)  
> 覆盖规模: 17 大系统章节 + 全量数据库元素分类字典 (826 页官方参考手册提炼)  
> 适用场景: 数据库树形层级导航、元素 Schema 校验（合法 Owner / Legal Member 规则）、属性与伪属性解析、Catalogue / Design / Draft / Spooler / System 等各类数据库体系查询。

* **严格有向树架构 (Directed Tree Architecture)**: 以 `WORL` 为根节点的严格所属层级，每个元素具备唯一明确的 Owner；杜绝孤立节点与非法挂载。
* **元素分类与 Schema**: 主干独立元素（`SITE`、`ZONE`、`EQUI`、`PIPE`、`STRU`、`DRWG` 等）与从属构件（`NOZZ`、`BRAN`、`VALV`、`SCTN` 等）的层级关系。
* **P-point 空间拓扑与连接**: 参数化特征点集（`PTSE`）、进出口流向点（`PARRIVE` / `PLEAVE`）、分支点及连接兼容性（`COCO`）。
* **属性系统与伪属性矩阵**: 通用与专用原生属性、字典库用户自定义属性（UDA）、以及由内核动态计算的只读伪属性（`POS WRT /*`、`CRFA`、`BBOX`、`CUTL`、`ARRI`、`LEAV` 等）。
* **全域数据库生态**: 深入覆盖 Catalogue (元件库)、Design (设计库)、Draft (出图库)、Dictionary (数据字典)、Schematic (原理图库)、Spooler (管段预制库) 及 System (系统库)。
* **配套文件**: [速查字典 (glossary.md)](skills/aveva-data-model/glossary.md) · [工程模式 (patterns.md)](skills/aveva-data-model/patterns.md) · [排错速查 (cheatsheet.md)](skills/aveva-data-model/cheatsheet.md) · [全量章节 (chapters/)](skills/aveva-data-model/chapters/)。

---

### 场景四：`aveva-pml-testing` — PML 单元测试套件 (编写、评审与离线门禁)
> 路径: [`skills/aveva-pml-testing/`](skills/aveva-pml-testing/SKILL.md)  
> 覆盖规模: 6 大核心章节 + 参考测试套件 + 23 条规则离线一致性门禁  
> 适用场景: 使用 PmlUnit 编写 `.pmlobj` 测试用例、评审易被静默忽略或不规范的测试、在 PDMS / E3D / Marine 中构建回归测试套件、以及在无 AVEVA 商业授权的 CI 环境中做静态测试门禁。  
> 框架依赖说明: 本技能基于并完全兼容开源的 [PoByBolek/PmlUnit](https://github.com/PoByBolek/PmlUnit) (MIT) 测试框架。在 AVEVA 实际宿主环境（PDMS / E3D / Marine）中交互式执行测试用例需要安装 PmlUnit 插件与 Runner 窗口；而在离线开发、用例编写、代码评审与 CI 门禁检查阶段，使用本技能及内置的 23 条离线静态门禁（`tools/test-pml-tests.ps1`）**完全零外部依赖、不需要任何 AVEVA 商业授权**。

* **机械化强制执行的测试用例契约**: 完整复刻上游 `TestCaseParser.cs` / `TestCase.cs` / `IndexFile.cs` 的五大发现规则（`*test.pmlobj` 命名、与文件名同名单一对象定义、单参 `PmlAssert`、无参 `setup`/`tearDown` 钩子、纯英文字母+数字方法名无下划线），将上游被静默丢弃的用例变为带文件和行号的明确 `ERROR`。
* **静默丢失故障分类法 (Silent-Drop Taxonomy)**: `E001`–`E012` 全面覆盖 Runner 显示“0 个测试”的盲区陷阱——遗漏 `pml.index` 中的 `/dir/` 路径行、路径行之前的乱序条目、缺少扩展名的索引项、注释行、`ANY` 类型成员、以及套件根目录未加入 `PMLLIB`。
* **`PmlAssert` 断言语义与陷阱**: 全量 11 种断言以及容易踩雷的边界机制——跨类型比较触发 `(2,779)`、`REAL` 浮点数比较精度、空字符串 `''` 为已赋值而 `object STRING()` 为未赋值、以及 `.instanceOf` 必须传入大写对象类型名。
* **高可测性工程设计**: 规范带状态返回的卫语句（避免弹窗 alert 阻断测试）、纯逻辑与数据库操作隔离、`UNDOABLE` 事务控制与临时构件清理、杜绝在测试用例中滥用全局当前元素 `!!CE`。
* **Headless 自动化与 CI 门禁**: `PmlTestRunner.run(...)` 批处理入口、双层门禁设计（每次提交运行离线静态检查，夜间运行宿主完整测试）。
* **配套文件**: [排错速查 (cheatsheet.md)](skills/aveva-pml-testing/cheatsheet.md) · [7 大测试设计模式 (patterns.md)](skills/aveva-pml-testing/patterns.md) · [术语速查 (glossary.md)](skills/aveva-pml-testing/glossary.md) · [上游架构内部解析 (references/)](skills/aveva-pml-testing/references/upstream-internals.md) · [离线门禁脚本 (tools/test-pml-tests.ps1)](skills/aveva-pml-testing/tools/test-pml-tests.ps1)。

---

## 🛠️ 安装与引入指南 (Universal Installation)

本套件遵循开放的 Agent Skills 标准，各技能以统一前缀 `aveva-*` 命名，在任何 AI 工具的技能列表中均具备极高的辨识度。

### 方式 A：全套引入（包含 .NET、PML、数据模型与测试全部 4 个场景）
直接将 `skills/` 下的技能目录全部复制到您的 AI 工具技能目录中：

```bash
# 复制全套到 OpenCode 全局技能目录
cp -r skills/* ~/.config/opencode/skills/

# 复制全套到 Claude Code 全局技能目录
cp -r skills/* ~/.claude/skills/

# 复制全套到 DeepSeek Harness 全局技能目录
cp -r skills/* ~/.dsh/skills/

# 复制全套到 Antigravity 全局技能目录 (PowerShell)
Copy-Item -Recurse skills/* "$env:USERPROFILE\.gemini\config\skills\"
```

### 方式 B：按场景按需引入（推荐根据工程类型选用）
* **进行 .NET / C# 插件开发**：复制 `skills/aveva-dev-dotnet`；
* **进行 PML 宏 / 表单 / 脚本开发**：复制 `skills/aveva-dev-pml`；
* **进行数据库层级、构件 Schema 与属性检索开发**：复制 `skills/aveva-data-model`；
* **进行 PML 单元测试与质量保障**：复制 `skills/aveva-pml-testing`（可与 `aveva-dev-pml` 配合使用，复用其语法解析器；在产品中运行测试需依赖 [PoByBolek/PmlUnit](https://github.com/PoByBolek/PmlUnit) 测试框架，离线编写与门禁校验则完全零依赖）。

### 方式 C：在工作区集成使用 (Cline / Cursor / Windsurf / DeepSeek Harness)
* 将本仓库 clone 到您的工程工作区；
* 在 Cline / Cursor / Windsurf 工作区规则文件（如 `.clinerules`、`.cursorrules` 或 `.windsurfrules`）中添加指引：
  > "For AVEVA .NET secondary development, refer to `skills/aveva-dev-dotnet/SKILL.md`. For PML automation, refer to `skills/aveva-dev-pml/SKILL.md`. For DABACON database hierarchies and attribute schemas, refer to `skills/aveva-data-model/SKILL.md`. For PML Unit test suites, refer to `skills/aveva-pml-testing/SKILL.md`."
* 在 DeepSeek Harness 中，直接将技能软链接或复制到项目根目录下的 `.dsh/skills/`（或 `.agents/skills/`）即可就绪。

### 方式 D：在 Web AI 与知识库中使用（Claude Projects, Custom GPTs, RAG）
将对应技能目录下的 `SKILL.md`、`cheatsheet.md` 和 `patterns.md` 作为知识库文件上传至您的项目中。

---

## 💡 提问与触发示例 (Example Prompts)

引入技能后，在日常对话中向 AI 提问即可自动激活：

* **.NET / CAF 场景**:
  > *"我想开发一个 AVEVA Marine 的吸附窗体插件，如何使用 CAF 的 WindowManager 和 CommandManager？请给出 C# 示例代码。"*
* **数据库操作场景**:
  > *"如何在 C# 中安全地读取和修改三维管道弯头的属性？需要注意哪些 STA 线程和事务控制事项？"*
* **PML 表单与界面场景**:
  > *"写一个 PML 2 表单，包含一个下拉选择框（SELECTOR）和一个用于展示构件属性的表格控件，要求带回调处理。"*
* **EDG 三维交互场景**:
  > *"如何在 PDMS 中使用 Event Driven Graphics (EDG) 实现让用户在三维视图中拾取设备并返回 DBREF？"*
* **排错与规范检查**:
  > *"检查这段代码中是否存在循环语法或编码问题，并给出符合 AVEVA 标准的重构方案。"*
* **PML 离线语法校验与 AST 分析**:
  > *"同时使用 tree-sitter 解析器（`parse-pml.ps1`）和 PML Studio 1.1 AST 检查器（`parse-pml.ps1 -Studio`）校验我的 PML 2 表单，并检查语法树及报告的错误或规范警告。"*
* **数据模型与层级导航场景**:
  > *"在 Design 数据库中，EQUI 和 PIPE 的标准下级层级关系是什么？有哪些 Owner/Member 约束规则？"*
* **伪属性与属性查询场景**:
  > *"查询 NOZZ 或 BRAN 元素时，有哪些可用的伪属性（如 :BORE、:POS、POS WRT /*），它们如何映射到原生数据库属性？"*
* **PML 单元测试与质量门禁场景**:
  > *"为一段管系计算函数编写符合 PmlUnit 契约的单元测试用例，包含 setup/tearDown 生命周期、PmlAssert 边界断言，并使用离线门禁脚本校验。"*

---

## ⚖️ AI Agent 实测基准与防幻觉评测 (Evals)

通用大语言模型（如 GPT-4o、Claude 3.5、Gemini 1.5 等）在面对工业软件二次开发时，由于公网训练语料匮乏与 AVEVA 封闭专有机制，极易发生致命幻觉。挂载技能套件前后的关键实测对比如下：

| 评测场景 | ❌ 未挂载技能时的常见 AI 幻觉 (Unskilled) | ✅ 挂载 `aveva-dev-skills` 后的规范输出 (Skilled) | AVEVA 宿主运行时后果 |
|---|---|---|---|
| **PML 循环控制流** | 凭空臆造 `while ... endwhile` 或 `for` | 严格使用 `do ... break if (...) ... enddo` | `(61,2) Command not recognised` 语法中断 |
| **Dabacon 数据库线程** | 开 `Task.Run` 多线程并发访问 `DbElement` | 严格遵守 STA 单线程主循环并加 `PdmsException` 防卫 | 触发底层 AccessViolation 进程瞬间闪退硬崩溃 |
| **PMLNet 跨语言桥接** | 使用 `int`/`float`，遗漏 `Assign()` 浅拷贝 | 强制使用 `double`、`ArrayList` 并实现 5 大契约 | `(81,146) Method not found` 无法调用 |
| **marAPI 船体原生对象** | 将 `MarDataBase`/`MarObject` 交给 .NET GC | 强制 `using` 或 `IDisposable` 确定性释放非托管指针 | 内存句柄泄漏，SAVE WORK 时模型损坏崩溃 |
| **CAF 插件界面解耦** | 在 Form 构造函数中写死按钮 `Click` 事件 | 注册全局 `Command`，界面通过 `.uic` XML 声明式解耦 | 按钮无法吸附、无法参与系统撤销与布局记忆 |
| **PMLLIB 索引与热更新** | 建议重启软件、随意大写文件名 | 强制小写命名、`pml rehash all` 重新索引、`reload form` | 文件找不到，修改代码在内存中始终不生效 |
| **PML 语法即时校验** | 交付未经语法验证的代码，包含非法控件子句或命令语法 | 双语法门禁：tree-sitter（`parse-pml.ps1`，强制 0 FAIL）+ 自包含 AVEVA PML Studio 1.1 AST 检查器（`check-pml.ps1` / `-Studio`，0 `ERROR` 校验并结合旧语法缺口研判） | 模块加载或控件初始化时发生不可恢复语法中断 |
| **PML 单元测试用例** | 臆造带下划线测试名 `.test_foo`、直接操作全局当前构件 `!!CE`、遗漏 `PmlAssert` 参数导致用例被静默忽略 | 严格遵守 PmlUnit 契约（纯字母数字方法名、`UNDOABLE` 事务隔离、单参断言）+ 离线 23 条门禁校验 (`test-pml-tests.ps1`) | Runner 界面显示空白（0 tests）且无任何报错，或执行时污染破坏实际模型库 |

👉 **查看完整的详细评测案例、测试 Prompt 与对比代码：[EVALS_zh.md](EVALS_zh.md) (English: [EVALS.md](EVALS.md))**。

---


## 📂 仓库目录结构 (Directory Structure)

```text
aveva-dev-skills/
├── assets/
│   └── banner.jpg                  # 仓库社交分享头图 (Social Preview Banner)
├── .gitignore
├── LICENSE                         # MIT 许可证与商标免责声明
├── EVALS.md                        # AI 评测基准与防幻觉报告 (英文)
├── EVALS_zh.md                     # AI 实测基准与防幻觉评测报告 (中文)
├── README.md                       # 英文说明文档
├── README_zh.md                    # 中文说明文档
└── skills/                         # 遵循 agentskills.io 规范的技能集
    ├── aveva-dev-dotnet/           # 场景一：.NET / CAF / MarAPI / Planar 技能
    │   ├── SKILL.md                # 技能主入口与核心心智模型 (name: aveva-dev-dotnet)
    │   ├── cheatsheet.md           # 架构决策树与排错 Heuristics
    │   ├── glossary.md             # 核心类库与术语速查字典
    │   ├── patterns.md             # 生产级架构模式与避坑指南
    │   ├── chapters/               # 10 大子系统深入指南 (ch01 - ch10)
    │   └── references/             # 4 大全量 API 参考手册
    ├── aveva-dev-pml/              # 场景二：PML 1/2 / GUI / EDG / Drafting 技能
    │   ├── SKILL.md                # 技能主入口与双架构法则 (name: aveva-dev-pml)
    │   ├── cheatsheet.md           # 诊断与避坑速查表
    │   ├── glossary.md             # 术语与系统对象字典
    │   ├── patterns.md             # 8 大生产级 PML 架构模式
    │   ├── chapters/               # 20 个完整系统章节 (ch01 - ch20)
    │   ├── references/             # 官方 PMLLIB 索引与已验证工程成例
    │   ├── tools/                  # 辅助工具脚本与离线质量门禁
    │   │   ├── regen-pmllib-index.ps1  # PMLLIB 索引自动重建脚本
    │   │   ├── pml-parse/          # Tree-sitter 离线语法校验与基准测试工具 (94.02% 解析率，支持 -Studio 透传)
    │   │   ├── pml-studio/         # 自包含 AVEVA PML Studio 1.1 AST 检查器 (21 项断言自检)
    │   │   └── pml-graph/          # 代码图谱构建与查询工具 (tree-sitter 底座)
    │   └── PMLLIB/                 # 官方 PML 原生源码快照 (~6,075 源码文件)
    ├── aveva-data-model/           # 场景三：DABACON 数据库模型、层级体系与属性导航
    │   ├── SKILL.md                # 技能主入口与数据库导航心智模型 (name: aveva-data-model)
    │   ├── cheatsheet.md           # 数据库类型与属性速查表
    │   ├── glossary.md             # 核心元素类型与术语字典
    │   ├── patterns.md             # 数据库检索与层级遍历模式
    │   └── chapters/               # 17 个参考手册完整章节 (ch01 - ch17)
    └── aveva-pml-testing/          # 场景四：PML 单元测试套件 (编写、评审与离线门禁)
        ├── SKILL.md                # 技能主入口与用例发现契约 (name: aveva-pml-testing)
        ├── cheatsheet.md           # 排错决策树：为何 Runner 显示空白？
        ├── glossary.md             # PML Unit / xUnit / PML 核心术语字典
        ├── patterns.md             # 7 大生产级可测性设计模式
        ├── chapters/               # 6 大系统章节 (ch01 - ch06)
        ├── references/             # 上游架构解析与进阶测试 Harness
        ├── assets/                 # MIT 参照测试套件、框架源码与模版
        └── tools/
            ├── test-pml-tests.ps1  # 离线一致性门禁脚本 (23 条规则，复刻上游发现逻辑)
            └── tests/              # 门禁脚本自检回归测试套件 (39 项断言)
```

---

## 📄 许可证与免责声明 (License & Disclaimer)

* 本项目基于 [MIT License](LICENSE) 开源。
* **第三方开源项目致谢**：  
  * `aveva-pml-testing` 基于并集成了 PoByBolek 开发的开源 [PmlUnit](https://github.com/PoByBolek/PmlUnit) 测试框架（遵循 MIT License）。
  * `aveva-dev-pml/tools/pml-studio/bin/` 内置了 AVEVA PML Studio 1.1 解析器/AST 运行时（`Aveva.Pml.dll`、`Irony.dll`、`Microsoft.VisualStudio.TextManager.Interop.dll`）及原始声明文件（[`AVEVA-PML-Studio-Notice.txt`](skills/aveva-dev-pml/tools/pml-studio/bin/AVEVA-PML-Studio-Notice.txt)）；相关程序集的使用仍受 AVEVA 条款约束。
* **商标与第三方知识产权免责声明**：  
  * AVEVA, PDMS, DABACON, PML 为 AVEVA Solutions Limited 或 Schneider Electric 的注册商标或商标。
  * 本知识库由独立二次开发工程师总结维护，旨在促进行业技术交流与 AI 辅助工程编程，**与 AVEVA Solutions Limited 或 Schneider Electric 官方无任何隶属、赞助或背书关系**。
