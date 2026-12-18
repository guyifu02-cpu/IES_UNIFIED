# IES_UNIFIED

园区综合能源系统（Park IES）优化调度与强化学习研究的配套代码，包含两组相互衔接的工程：

| 目录 | 语言 | 内容 |
|---|---|---|
| `main.m` / `01_模型` / `02_算例` / `03_绘图` | MATLAB | 第三章：日前—日内滚动优化调度、广义储能与低碳机制消融、碳因子敏感性分析及成图 |
| `06_预测算法` | MATLAB | 第二章：NGBoost-ELM-GRU 组合风光功率预测（纯基础功能实现，不依赖工具箱） |
| `_chapter4_review/CHAPTER4_CLEAN` | Python | 第四章：`parkies` 强化学习框架，EV 车队有序充电调度（RPCD-LyDDPG） |

> 本仓库只包含**代码与运行所需的输入数据**。算例输出（`04_结果/`）、论文图件（`05_图/`）、
> 论文正文与参考文献材料均由 `.gitignore` 排除，不入版本库。

## 目录结构

```
IES_UNIFIED/
├── main.m                     第三章总入口（任务路由 + 路径设置）
├── typical_day.csv            典型日负荷/新能源输入
├── 01_模型/                   第三章物理与优化模型
│   ├── set_params.m           参数装配
│   ├── prepare_data.m         数据准备（可接入第二章预测包）
│   ├── run_case.m             单算例驱动
│   ├── solve_day_ahead.m      日前调度
│   ├── solve_intraday.m       日内滚动修正
│   ├── scenario_eval.m        场景评价
│   ├── ges_metrics.m          广义储能指标
│   ├── results_store.m        结果存取
│   ├── audit_result.m         结果审计
│   ├── scene_builder.m        场景构造
│   └── data/ch3_case_input.xlsx
├── 02_算例/                   第三章算例脚本
│   ├── run_day_ahead.m        日前算例
│   ├── run_ges_ablation.m     广义储能消融（G0~G3）
│   ├── run_lowcarbon_ablation.m  低碳机制消融（S0~S3）
│   ├── run_intraday_rolling.m 日前—日内滚动修正
│   └── run_carbon_sensitivity.m  碳价/奖励折减/配额敏感性
├── 03_绘图/
│   ├── plotkit.m              绘图工具集
│   └── plot_ch3.m             第三章图 3-4 ~ 3-27
├── 06_预测算法/               第二章预测（详见其 README）
│   ├── ngboost_{train,predict}.m / cart_{train,predict}.m
│   ├── elm_{train,predict}.m / gru_{train,predict}.m
│   ├── entropy_weights.m / eval_metrics.m
│   ├── make_demo_data.m
│   ├── run_ch2_prediction.m   第二章总入口
│   └── data/                  新疆哈梨风光 2019 实测数据（15 min，35040 点）
└── _chapter4_review/CHAPTER4_CLEAN/
    └── 第四章 Python 工程（详见其 README）
        ├── main.py            CLI 入口
        ├── experiments.py     16 个实验的声明与执行
        ├── parkies/           模型 / MDP / 智能体 / 指标 / 训练框架
        ├── plotting/code/     论文图
        ├── tools/             回归与静态检查门禁
        ├── tests/             不变量测试与黄金基线
        └── docs/              参数手册、模型常数表、质量清单
```

## 环境要求

**MATLAB 工程（第二、三章）**

- MATLAB R2020a 或更新版本
- 第二章算法为纯 MATLAB 实现，**无需任何工具箱**
- 第三章调用 YALMIP + 外部求解器（默认按 `D:\yalmip` 加入路径，见 `main.m`）；
  求解器中 `intlinprog` 相关的日内模型亦可用 MATLAB Optimization Toolbox

**Python 工程（第四章）**

- Python 3.9+
- numpy、torch、scikit-learn；绘图另需 matplotlib、pandas
- 依赖在工程根目录直接运行，无需安装

## 快速开始

### 第三章

```matlab
cd('D:\IES_UNIFIED')

main                    % 全部算例：日前 → 消融 → 滚动 → 敏感性 → 绘图
main('day_ahead')       % 日前调度算例
main('ges')             % 广义储能消融（G0~G3）
main('lowcarbon')       % 低碳机制消融（S0~S3）
main('rolling')         % 日前—日内滚动修正
main('sensitivity')     % 碳因子敏感性
main('plot')            % 只重画最近一次算例对应的图
```

`main.m` 负责设置全部路径（`01_模型`、`02_算例`、`03_绘图`、`06_预测算法`），
其余脚本不再各自改路径。

第三章的图 3-4 至图 3-27 可单独重画。详见[论文插图与 Word 排版说明](03_绘图/README.md)。

### 第二章

```matlab
main('ch2')                              % 完整规格（28800 训练 / 6240 测试）
run_ch2_prediction('quick', true)        % 快速验证（1 h 降采样）
run_ch2_prediction('targets', 'wind')    % 只跑风电
```

### 第四章

```bash
cd _chapter4_review/CHAPTER4_CLEAN
python main.py smoke            # 30 秒自检：环境 + 规则基线
python main.py list             # 列出 16 个实验
python main.py run E1           # 跑单个实验
python main.py all              # 按顺序跑全部实验
python main.py figures          # 生成论文图（只读 results/）

python -m pytest tests -q       # 不变量测试
python tools/run_gates.py       # 全部门禁（任一不过即非零退出）
```

## 两章之间的衔接

`run_ch2_prediction` 把测试集按时刻聚合成 96 点典型日，写入预测包；
第三章 `prepare_data.m` 通过 `p.prediction.source = 'external'` 自动读取，
插值到 24 点后作为 `P_WT_av_DA` / `P_PV_av_DA`；找不到预测包时回退到内置
合成轨迹并告警。因此第三章程中的源侧偏差修正基于真实预测误差。

## 数据说明

- `typical_day.csv`、`01_模型/data/ch3_case_input.xlsx`：第三章算例输入。
- `06_预测算法/data/*.csv`：新疆哈梨风电场/光伏电站 2019 年实测数据（15 min，35040 点），
  取自公开数据集仓库 `Yangguiyan11111/Wind-solar-Power-Forecasting-Datasets`。
  该仓库未附许可证，**引用前请自行核实原始出处与授权要求**。
  `data/raw/` 为上游原始 CSV（GBK）留档。

## 说明

- 第二、四章实现与对应论文原始设定存在若干差异（数据来源、权重估计口径、MAPE 计算口径等），
  各工程 README 中均有逐条声明，指标数值不可直接与论文原表对标。
- 本仓库不包含任何算例结果、中间文件或成图，克隆后首次运行即会重新生成到本地 `04_结果/`、`05_图/`。
