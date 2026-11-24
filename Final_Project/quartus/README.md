# quartus/

Quartus 工程文件（`.qpf`、`.qsf`）和 `.mif`。编译产物（`db/`、`incremental_db/`、`output_files/`）不提交。
引脚分配从 lab 里的 `DE1_SoC.qsf` 复制过来。

## 上板

1. 用 Quartus 打开 `quartus/graph_war.qpf`，顶层是 `graph_war_top`
2. Processing → Start Compilation
3. Tools → Programmer 烧 `output_files/graph_war.sof`
4. 接 PS/2 键盘和 VGA 显示器，按 KEY0 开始

`graph_war.qsf` 已经列好 `src/` 下要用的文件和 DE1-SoC 引脚。
