# tb/

每个 module 一个 testbench：`tb_<module>.v`。

- 用 `$readmemh` 读入 `sim/expected/` 里由 `tools/golden.py` 生成的期望值，自动比较。
- 结束时打印 `PASS` 或第一个不一致的位置。
- 计时很长的参数在仿真时调小（例如 `rate_div #(.N(4))`）。
