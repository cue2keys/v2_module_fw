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
特定のモジュールが利用するアドレスは、`i2c_reserved_addrs.txt`で除外しています。
`I2C_ADDR` は16進数として扱われ、`I2C_ADDR=random` はこのファイルにある単一アドレスと範囲指定の両方を尊重します。

```bash
cd key4
make build
make
make write_i2c I2C_ADDR=15
```

上記は `0x15` を書き込みます。

ランダムなアドレスを書き込むこともできます。
多くのモジュール初期化する際、アドレスが被らないようにするのに便利です。

```bash
cd key4
make build
make
make write_i2c I2C_ADDR=random
```

`i2c_reserved_addrs.txt` では `3C` のような単一アドレスと `20-28` のような範囲指定、さらに `0x20-0x28` のような `0x` 付き表記も利用できます。
