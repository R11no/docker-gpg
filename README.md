# GPG Docker Image

MacなどGPGコマンドが標準で入っていない環境で、Docker上でGPGキーの生成・管理を行うためのツール。

- Alpine Linux ベース
- マルチステージビルド（スクリプト準備と実行環境を分離）
- コンテナ内で `gpguser` (UID 1000) として実行
- インタラクティブプロンプトでパスフレーズを入力（シェル履歴やプロセスリストに残さない）

## ビルド

```sh
make build
```

## 使い方

すべてのコマンドは `docker run --rm` ベースで、コンテナ内に入る必要はありません。
生成されたキーはホスト側の `./gnupg/` ディレクトリ（`GPG_DIR` で変更可能）に出力されます。

### キー生成（メールアドレス・名前指定）

```sh
make keys email=you@example.com name='Your Name'
```

実行するとパスフレーズの入力を求められます（空Enterでパスフレーズなし）。

### 匿名キー生成

```sh
make keys_anon
```

### 公開鍵の表示

```sh
make get_key email=you@example.com
```

秘密鍵（サブキー）を表示する場合:

```sh
make get_key email=you@example.com type=private
```

### キーのインポート

```sh
make import email=you@example.com
```

### イメージ削除

```sh
make clean
```

## オプション

| 変数 | デフォルト | 説明 |
|------|-----------|------|
| `IMAGE` | `docker-gpg:latest` | 使用するDockerイメージ名 |
| `GPG_DIR` | `$(pwd)/gnupg` | キー出力先ディレクトリ |

```sh
# カスタムイメージ名でビルド・実行
make build IMAGE=my-gpg:v1
make keys email=you@example.com name='Your Name' IMAGE=my-gpg:v1

# キー出力先を変更
make keys email=you@example.com name='Your Name' GPG_DIR=~/my-keys
make get_key email=you@example.com GPG_DIR=~/my-keys
```

## 出力ファイル

キー生成後、`GPG_DIR` に以下のファイルが出力されます:

| ファイル | 内容 |
|---------|------|
| `<email>.private.gpg-key` | 秘密鍵（マスター） |
| `<email>.private.gpg-subkeys` | 秘密鍵（サブキー） |
| `<email>.public.gpg-key` | 公開鍵 |
| `<email>.rev` | 失効証明書 |
