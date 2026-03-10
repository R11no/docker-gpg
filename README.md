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

Git署名のMVPを試す場合は、この段階では空Enterでパスフレーズなし鍵を作成してください。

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

### Git署名のMVP

MacにGPGをインストールせず、ホスト側のGitからDocker内のgpgを呼んで署名するための最小構成です。

前提:

- Dockerが利用できること
- GitHubへ公開鍵登録済みであること
- 署名用の鍵が `GPG_DIR` に出力済みであること
- MVPではパスフレーズなし鍵が最も簡単

まず鍵を作成します。

```sh
make keys email=you@example.com name='Your Name'
```

パスフレーズなしで試す場合は空Enterにしてください。

次にGit設定を入れます。

```sh
make git_sign_setup email=you@example.com
```

この署名機能を追加した後に初めて使う場合や、[scripts/git-gpg-sign.sh](scripts/git-gpg-sign.sh) など署名用スクリプトを更新した後は、先にイメージを再ビルドしてください。

```sh
make build
```

初回は次でも構いません。

```sh
make git_sign_init email=you@example.com
```

既定では `git config --global` に対して以下を設定します。

- `gpg.program`
- `gpg.format=openpgp`
- `user.signingkey`
- `commit.gpgsign=true`
- `tag.gpgsign=true`
- `docker-gpg.email`
- `docker-gpg.image`
- `docker-gpg.gpgdir`

パスフレーズ付き鍵を使う場合は、鍵ディレクトリとプロンプト設定も合わせて入れてください。

```sh
make git_sign_setup email=you@example.com GPG_DIR=$(pwd)/gnupg promptpassphrase=true
```

ローカルリポジトリだけに設定したい場合は次を使います。

```sh
make git_sign_setup email=you@example.com scope=local
```

設定確認:

```sh
make git_sign_show
```

実際のコミットを作らずに署名経路だけ確認したい場合:

```sh
make git_sign_dryrun
```

その後、任意のGitリポジトリで通常通り署名付きコミットやタグ作成ができます。

```sh
git commit -S -m "signed commit"
git tag -s v1.0.0 -m "signed tag"
```

MVPの既定動作では、無パスフレーズ鍵を前提に非対話で署名します。

パスフレーズ付き鍵を使う場合は、次のように明示的にプロンプトを有効化してください。

```sh
git config --global docker-gpg.promptpassphrase true
```

macOS で VS Code の Source Control UI からコミットする場合は TTY が無いため、標準のパスワード入力ダイアログへ自動フォールバックします。

毎回手動入力したい場合は、次で十分です。

```sh
git config --global --unset-all docker-gpg.passphrasecommand
git config --global --unset-all docker-gpg.passphrasefile
make git_sign_setup email=you@example.com GPG_DIR=$(pwd)/gnupg promptpassphrase=true
```

手動入力を優先しつつ、空入力のときだけ macOS Keychain へフォールバックしたい場合は、passphrasecommand を設定します。

```sh
security add-generic-password -a "$USER" -s docker-gpg-passphrase -w 'your passphrase' -U
make git_sign_setup email=you@example.com GPG_DIR=$(pwd)/gnupg promptpassphrase=true passphrasecommand='security find-generic-password -w -a "$$USER" -s docker-gpg-passphrase'
```

この設定では、まず手動入力ダイアログが出て、空のまま確定した場合だけ Keychain から値を取得します。

ファイルフォールバックを使う場合は、パスフレーズを書いたファイルを 600 権限で置き、そのパスだけを Git 設定へ保存します。

```sh
mkdir -p ~/.config/docker-gpg
chmod 700 ~/.config/docker-gpg
printf '%s' 'your passphrase' > ~/.config/docker-gpg/passphrase.txt
chmod 600 ~/.config/docker-gpg/passphrase.txt
make git_sign_setup email=you@example.com GPG_DIR=$(pwd)/gnupg promptpassphrase=false passphrasefile=~/.config/docker-gpg/passphrase.txt
```

この設定を入れると、VS Code UI からのコミットでも毎回そのファイルを読んで署名できます。Keychain 経由より安全性は落ちます。

または、非対話テストやCI風の検証では、その都度環境変数から渡せます。

```sh
DOCKER_GPG_PASSPHRASE='your passphrase' git commit -S -m "signed commit"
```

コマンド出力から渡したい場合:

```sh
DOCKER_GPG_PASSPHRASE_COMMAND='security find-generic-password -w -a "$USER" -s docker-gpg-passphrase' git tag -s v1.0.0 -m "signed tag"
```

ファイルから読みたい場合:

```sh
DOCKER_GPG_PASSPHRASE_FILE=~/.config/docker-gpg/passphrase.txt git tag -s v1.0.0 -m "signed tag"
```

入力値はGit設定へ保存せず、コンテナ内の gpg には loopback pinentry と専用ファイルディスクリプタ経由で渡します。

このMVPでは、Gitが [scripts/git-gpg-docker.sh](scripts/git-gpg-docker.sh) を `gpg.program` として呼び、そのスクリプトが Docker コンテナ内の [scripts/git-gpg-sign.sh](scripts/git-gpg-sign.sh) に処理を渡します。コンテナ内では公開鍵と秘密サブキーを一時 keychain に import して、その場で署名します。

制約:

- 署名のたびに一時 keychain を作るため、常駐の `gpg-agent` は使いません
- `make git_sign_setup` を実行した場所の [scripts/git-gpg-docker.sh](scripts/git-gpg-docker.sh) と `GPG_DIR` をGit設定へ保存します

パスフレーズ付き鍵でも署名は可能ですが、毎回入力が必要です。永続 agent によるキャッシュや pinentry 最適化は次の段階で追加できます。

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
