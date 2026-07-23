# v2_module_fw

くっつきー2のモジュール用ファームウェアです。
キー、マグネキー、ロータリーエンコーダーが該当します。

[ch32fun](https://github.com/cnlohr/ch32fun)を利用し、CH32V006のFWを生成します。

## 必要なもの

- `bash`
- `make`
- `git`
- RISC-V GCC ツールチェーン
  - `riscv64-unknown-elf-gcc`
  - `riscv-none-elf-gcc`
  - `riscv64-elf-gcc`
- newlib の libc ヘッダ

`generated/include/` は、別リポジトリが生成したコードです。
このリポジトリに含まれている前提なので、追加生成は不要です。

## セットアップ

```bash
./tools/prepare-vendor.sh
```

## ビルド

```bash
./tools/build-local.sh --artifact-dir ./out
```

`./out`に`.bin`などの成果物が生成されます。

### 個別ビルド

```bash
cd key4
make build
```

`re` と `magKey4` も同様です。

## ビルドして書き込む

FWを書き込む場合は、WCH-LinkEを利用し、下記の通り接続してください。

- (WCH-LinkE) GND - (モジュール) GND
- (WCH-LinkE) VCC - (モジュール) VCC
- (WCH-LinkE) SDIO - (モジュール) SCL

その後、下記のコマンドを実行すると書き込まれます。

```bash
cd key4
make build
make
```

`re` と `magKey4` も同様です。
異なるモジュールにも書き込めるので、対象を間違えないよう注意しましょう。

### ビルド済みバイナリを書き込む

ビルドをせず、既存の `.bin` ファイルを直接書き込むことができます。

```bash
cd key4 # whatever
make flash_bin BIN=path/to/firmware.bin
```

書き込み先セクションを指定することもできます（デフォルトは `flash`）。

```bash
cd key4 # whatever
make flash_bin BIN=path/to/firmware.bin SECTION=flash
```

### I2Cアドレスを指定して書き込む

minichlinkを使い、特定のI2Cアドレス指定してoption byteに書き込むことができます。
`make write_i2c` は最新ファームウェアのビルド・書き込みと I2Cアドレスの設定を
1回の minichlink 接続でまとめて行うため、別途 `make` / `make flash` を実行する
必要はありません（先にファームウェア、続けて option byte を書き込みます）。
特定のモジュールが利用するアドレスは、`i2c_reserved_addrs.txt`で除外しています。
`I2C_ADDR` は16進数として扱われ、`I2C_ADDR=random` はこのファイルにある単一アドレスと範囲指定の両方を尊重します。

```bash
cd key4
make write_i2c I2C_ADDR=15
```

上記はファームウェアを書き込みつつ `0x15` を設定します。

ランダムなアドレスを書き込むこともできます。
多くのモジュール初期化する際、アドレスが被らないようにするのに便利です。

```bash
cd key4
make write_i2c I2C_ADDR=random
```

`i2c_reserved_addrs.txt` では `3C` のような単一アドレスと `20-28` のような範囲指定、さらに `0x20-0x28` のような `0x` 付き表記も利用できます。

書き込みが成功するたびにアドレスをひとつずつインクリメントすることもできます。
書き込めたアドレスは `tmp/i2c_written_addrs.txt`（gitignore 済み）に追記され、次回はその続きのアドレスが使われます。
`i2c_reserved_addrs.txt` のアドレスは従来通りスキップされます。

```bash
cd key4
make write_i2c I2C_ADDR=next
```

最初からやり直したい場合は `tmp/i2c_written_addrs.txt` を削除してください。

### I2Cアドレスを連続書き込みする

多数のモジュールを順番に初期化する場合は、`write_i2c_loop` が便利です。
各試行で最新ファームウェアと次のI2Cアドレスを1回の接続でまとめて書き込むため、
fw 書き込みのために別途デバイスを差し替える必要はありません。
デフォルトでは5秒間隔で `I2C_ADDR=next` 相当の書き込みを試行し、失敗時（モジュール未接続など）は何もせず同じアドレスを再試行、成功時のみアドレスを記録して次のアドレスへ進みます。
書き込みが成功したらモジュールを次のものに差し替えてください。停止は Ctrl-C です。

```bash
cd key4
make write_i2c_loop
```

書き込み間隔は `I2C_WRITE_INTERVAL` で変更できます（デフォルトは5秒）。

```bash
cd key4
make write_i2c_loop I2C_WRITE_INTERVAL=2  # 2秒間隔
```

read protection が掛かったモジュールに当たった場合は、`minichlink -p` 相当で
read protection を自動解除（＝そのモジュールの flash を全消去）してから同じアドレスで
書き込みを再試行します。これはこれから書き込むモジュールなので実害はありません。
解除しても読み出し保護が残る異常なモジュールでは、無限に再試行せずメッセージを出して停止します。
