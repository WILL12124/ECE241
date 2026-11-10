# Graph War — ECE241 Final Project

Team: Tony Zuo (display & input) · William Li (math & game logic)
Design spec: [docs/manual.md](docs/manual.md)

## 目录结构

| 目录 | 内容 |
|---|---|
| `src/` | 所有设计文件（`.v`）和共用的 `params.vh` |
| `tb/` | 所有 testbench，命名为 `tb_<module>.v` |
| `sim/` | ModelSim 工程、`.do` 脚本、testbench 用的期望值文件 |
| `quartus/` | Quartus 工程（`.qpf`/`.qsf`）、`.mif` 文件 |
| `tools/` | Python 脚本（golden model 等） |
| `docs/` | manual、milestone PDF、slides、截图 |

## 约定

- 一个 module 一个文件，文件名 = module 名（`src/curve_walker.v`）。
- 常量只写在 `src/params.vh`，其他文件用 `` `include "params.vh" ``。
- 课程提供的 IP（`vga_adapter`、`PS2_Controller`）放在 `src/ip/`，文件开头注明出处和修改。
- 每个 module 都要有自己的 testbench，并且能自动报告 PASS / FAIL。
- 能跑通的版本就 commit；每个 milestone 打 tag（`m1`、`m2`）。
