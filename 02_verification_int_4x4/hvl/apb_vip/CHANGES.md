# apb_vip (master only) 修改紀錄

來源：https://github.com/asveske/apb_vip （master branch, commit 91d5423）
只複製 `src/common` 與 `src/master`；slave agent 與原 tb 沒有使用。

| 檔案 | 修改 |
|---|---|
| `master/apb_master_driver.svh` | 改成在 **negedge** 驅動 SETUP / ACCESS / IDLE；讀取時把 PRDATA 寫回 item（原版不回傳讀值，sequence 無法 poll DONE）；`vif.master.X` 改成 `vif.X`；`wait_for_reset` 改成等 reset 拉低再放開；訊息改用 `uvm_info(UVM_HIGH)` |
| `master/apb_master_monitor.svh` | 改成在 **negedge** 取樣，PSEL & PENABLE & PREADY 時記錄一筆交易；訊息改為 UVM_HIGH |
| `master/apb_master_seq_item.svh` | `convert2string()` 改成單行格式 |
| `common/apb_base_seq_item.svh` | 加上 `uvm_field_*` 巨集，讓 `item.print()` 印出 apb_tr / addr / data / delay |
| `common/apb_if.sv` | `read_transfer` property 補上分號 |

匯流排寬度維持 VIP 預設的 32/32；在 `hvl/matmul_env/matmul_uvm_tb.sv` 只接 PADDR[7:0]、PWDATA[15:0]，PRDATA 高 16 位補 0。
