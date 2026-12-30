# 更新日志（CHANGELOG）

本项目的所有重要变更都会记录在此文件中。格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)。

---

## [2.0.1] - 2026-12-30

### 变更（Changed）
- **方案选单快捷键与 URL 识别**：在 [`default.yaml`](default.yaml) 的 `switcher/hotkeys` 中默认启用 `Alt+grave`（并注释说明 Linux GNOME/Ubuntu 下与「切换同应用窗口」的冲突，预留注释状态的 `Control+grave`），同时在 `recognizer/patterns/url` 中补充 `google[.]`。

### 修复（Fixed）
- **小鹤双拼飞键候选排序异常**：将 [`flypy_chord_rule.yaml`](flypy_chord_rule.yaml) 中目标为空码及极低频生僻字碰撞的 9 条规则（`qn→fn`、`iy→iw`、`vg→vk`、`dr→df`、`te→df`、`dq→df`、`lm→nz`、`i([kl])→ix`、`b([fg])→s$1`）移出 `/correction` 改为等权飞键，其余与常用音节碰撞的 20 条规则（含拆分出的 `nq→nf`）继续保留 `/correction`。彻底修复在开启自动造句时 `librime` 将 `/correction` 整词判定为不可靠候选并强行触发 `MakeSentence` 导致生造单字组合（如 `wjvk` →「万拽」）反超词库真词（「完整」）排在首位的问题，同时完整保留自动造句与默认语法权重。

---

## [2.0.0] - 2026-12-30

### 新增（Added）
- **集成小鹤双拼方案**：新增 [`double_pinyin_flypy.schema.yaml`](double_pinyin_flypy.schema.yaml)（基于 [`double_pinyin_mspy.schema.yaml`](double_pinyin_mspy.schema.yaml) 改造），完整继承白霜词库（`rime_ice.dict.yaml`）、八股文语言模型（`zh-moqi.gram`）、墨奇辅助码（`rime_frost_aux`）、双拼通用声母简码（`shuangpin_jian`）与全部安全 Lua 滤镜，使用独立棱镜 `prism: double_pinyin_flypy`，与微软双拼、全拼严格隔离。
- **小鹤双拼中英混输词表**：新增 [`en_dicts/cn_en_flypy.txt`](en_dicts/cn_en_flypy.txt)（同步自 `iDvel/rime-ice`），适配 `table_translator` 精确键位匹配。
- **小鹤音码飞键规则**：引入 [`flypy_chord_rule.yaml`](flypy_chord_rule.yaml)（来源：[`boomker/rime-fast-xhup`](https://github.com/boomker/rime-fast-xhup/blob/main/flypy_chord_rule.yaml)），包含左右飞键音码规则与低权重 `/correction` 纠错规则。
- **英文棱镜按方案拆分与公共片段抽取**：
  - 新增 [`melt_eng_common.yaml`](melt_eng_common.yaml) 存放通用英文数字/符号/大小写派生规则，供各英文棱镜方案单向 `__include` 引用（0 循环依赖警告）。
  - 新增 [`melt_eng_mspy.schema.yaml`](melt_eng_mspy.schema.yaml)（微软双拼独立英文棱镜）与 [`melt_eng_flypy.schema.yaml`](melt_eng_flypy.schema.yaml)（小鹤双拼独立英文棱镜），共用同一份 `melt_eng.dict.yaml` 词库，不加入 `schema_list`。
- **可开关飞键补丁**：新增 [`double_pinyin_flypy.custom.yaml`](double_pinyin_flypy.custom.yaml)，以 `speller/algebra/+:` 追加方式挂载 `flypy_chord_rule:/patch`，不覆盖原有小鹤拼写运算；注释或删除对应两行并重新部署即可恢复原版小鹤双拼。
- **`Ctrl+t` 候选词一键置顶 / 取消置顶**：新增零外部依赖单文件脚本 [`lua/pin_word.lua`](lua/pin_word.lua)，同时挂载至微软双拼（`double_pinyin_mspy`）、小鹤双拼（`double_pinyin_flypy`）与白霜全拼（`rime_frost`）：
  - 在 [`default.yaml`](default.yaml) 中统一配置默认快捷键 `pin_cand` / `unpin_cand: "Control+t"`（支持同键切换）。
  - 置顶记录统一持久化至用户目录纯文本 TSV 文件 `pin_word_records.txt`（文件内部按 `schema_id` 严格隔离，三方案互不串台，且已加入 [`.gitignore`](.gitignore)）。
  - 采用临时文件（`.tmp`）安全落盘并校验写入/关闭返回值，防止异常退出或磁盘满丢失置顶数据；对 `schema_id` 做净化及空值/`#` 拦截。
  - 含墨奇辅助码引导符 `` ` `` 的临时筛选串自动忽略不写入置顶表；无置顶词时滤镜零开销直通，有置顶词时不截断后续候选。
- **统一跨平台换行符**：新增 [`.gitattributes`](.gitattributes)，强制文本文件使用 `LF` 换行，二进制模型与缓存文件标记为 `binary`。

### 变更（Changed）
- **方案选单**：在 [`default.yaml`](default.yaml) 的 `schema_list` 中注册 `double_pinyin_flypy`。
- **英文方案棱镜隔离**：[`melt_eng.schema.yaml`](melt_eng.schema.yaml) 精简为纯英文与全拼专用棱镜；[`double_pinyin_mspy.schema.yaml`](double_pinyin_mspy.schema.yaml) 与 [`double_pinyin_flypy.schema.yaml`](double_pinyin_flypy.schema.yaml) 分别改为依赖并挂载 `melt_eng_mspy` 与 `melt_eng_flypy` 棱镜，彻底杜绝跨方案串码。
- **文档更新**：更新 [`README.md`](README.md) 的方案列表、文件架构图、方案与组件引用矩阵、快捷键速查表、Lua 安全审计记录与小鹤飞键开关说明 FAQ，并修正 [`COMPARISON.md`](COMPARISON.md) 中遗留的 2 处 `my-rime` 名称引用为 `rime-pure`。

### 修复（Fixed）
- **跨平台 CRLF 兼容**：[`lua/aux_lookup_filter.lua`](lua/aux_lookup_filter.lua) 读取 `moqi_aux_code.txt` 时剥离行尾 `\r`，防止 Linux/macOS 下残留 `\r`。
- **UTF-8 防崩溃兜底**：[`lua/aux_lookup_filter.lua`](lua/aux_lookup_filter.lua) 与 [`lua/select_character.lua`](lua/select_character.lua) 在调用 `utf8.codes` / `utf8.offset` 前增加 `utf8.len` 有效性校验，避免异常字节导致 Lua 抛错。

### 说明 / 未变更范围
- 明确 `flypy_chord_rule.yaml` 为小鹤双拼专属规则片段，不适用于微软双拼或全拼；未对微软双拼或全拼添加任何飞键规则。

---

## [1.0.1] - 2026-12-22（main 分支未打标签）

### 变更（Changed）
- 统一 [`README.md`](README.md) 与 [`COMPARISON.md`](COMPARISON.md) 中的项目名称引用为 `rime-pure`（`5de8f80`）。

---

## [1.0.0] - 2026-12-13

### 新增（Added）
- 初始发布跨平台 Rime 配置（`edafad5`）：
  - 主方案：微软双拼（`double_pinyin_mspy`）、白霜全拼（`rime_frost`）、冷英纯英文（`melt_eng`）。
  - 词库与模型：整合白霜核心词库、`cn_dicts_cell/` 专业细胞词库、`zh-moqi.gram` 八股文统计语言模型。
  - 增强功能：墨奇辅助码（`rime_frost_aux`）、双拼通用声母简码（`shuangpin_jian`）、精选纯内存安全 Lua 扩展（Emoji 降频、双模式日期、短英文降权、错音提示、以词定字等）。
  - 跨平台前端：对齐 Windows（`weasel`）、macOS（`squirrel`）、Linux（`ibus_rime`）配置，默认经典竖排 + 行内预编辑。
