# RemoDeck プロトコル v1

この文書は RemoDeck v1 の通信の**正本**である。iPhone アプリ（Flutter/Dart、`cryptography` パッケージ）と Mac アプリ（Swift、CryptoKit）はどちらもこの文書だけを見て実装でき、両者は `protocol/test-vectors.json` の共有テストベクタで互いに一致することを確認する。

- 文書中の「MUST」「MUST NOT」「SHOULD」は RFC 2119 の意味で使う。
- 16進表記は小文字、バイト列の連結は `||` で表す。
- 「iPhone」は接続を始める側（initiator、`i`）、「Mac」は待ち受ける側（responder、`m`）を指す。

---

## 1. 全体像

```
 iPhone (initiator)                                         Mac (responder)
  s_i: 長期 X25519 鍵                                        s_m: 長期 X25519 鍵
  e_i: この接続用の使い捨て鍵                                 e_m: この接続用の使い捨て鍵

  ── WebSocket 接続 (ws://<host>:<port>/) ───────────────────────────────────▶

  ① テキストフレーム（平文 JSON）
     hello {v, mode, name, commit=SHA-256(s_i.pub||e_i.pub)}  ─────────────▶
                                                     v 検査、e_m 生成
  ② テキストフレーム（平文 JSON）
  ◀─────────────────────────  hello_ack {v, name, os, id, s=s_m.pub, e=e_m.pub}
     検査・ピン留め照合
  ③ テキストフレーム（平文 JSON）
     reveal {s=s_i.pub, e=e_i.pub}  ──────────────────────────────────────▶
                                                     commit 照合

  両者: ikm = ee || es || se、th = SHA-256(hello || hello_ack || s_i.pub || e_i.pub)
        k_i2r, k_r2i, SAS を導出（§4）

  ④ 以降はすべてバイナリフレーム（暗号化）
     confirm (iPhone→Mac counter 0) ──────────────────────────────────────▶
                                                     復号できて初めて「接続要求」として扱う
  ◀─────────────  Mac の最初のメッセージ: connected / pair_result / busy / error
  ─────────────▶  制御メッセージ（mouse_move など）
  ◀─────────────  pong / clipboard_sync / mac_permission_ok / error
```

- ハンドシェイクは平文 JSON のテキストフレーム3通（①②③）。
- ④以降、WebSocket のテキストフレームは使わない。受け取ったら即切断する（§7）。
- 認証は「相手の長期秘密鍵を持っていなければ正しい鍵を導出できない」ことによる暗黙的な認証（Noise の `ee, es, se` 相当）に、iPhone の `confirm` による鍵確認を加えたもの。初回は SAS（6桁の確認コード）を人間が目で照合することで長期公開鍵を相互に信頼する。
- iPhone は①で自分の鍵を**ハッシュで約束（コミット）**し、Mac の鍵を見た後の③で中身を明かす。これにより中間者が SAS を総当たりで一致させることを防ぐ（§4.6）。

---

## 2. トランスポート

| 項目 | 値 |
|---|---|
| プロトコル | WebSocket（RFC 6455）、`ws://`（TLS なし。暗号化は本書の層で行う） |
| パス | `/` |
| 既定ポート | 8765（使用中なら Mac はシステム任せのポート。Bonjour / QR で通知） |
| ハンドシェイク | 平文 JSON の**テキストフレーム**3通 |
| ハンドシェイク後 | すべて**バイナリフレーム** |
| 1フレームの最大長 | ハンドシェイクのテキストフレーム: 4096 バイト。バイナリフレーム: **65536 バイト（64KiB）**（WebSocket ペイロード全体、counter と tag を含む） |
| 生存確認 | TCP キープアライブ（Mac 側で必須、下記）。加えて WebSocket の ping/pong 制御フレーム（任意の間隔、いつでも可）、または ACTIVE 中のアプリ層の `ping`/`pong`（§6.2） |

上限を超えるフレームを受け取った側は MUST 即座に切断する。

**生存確認（Mac 側）**: Mac は受理したすべての TCP 接続で MUST TCP キープアライブを有効にする（無通信 5 秒で開始、2 秒間隔、3 回応答がなければ切断。合計約 11 秒）。Wi-Fi の切断やスリープで iPhone が消えた接続を、OS の既定（数時間）まで ACTIVE のまま残さないためである。Mac は ping を自分から送らなくてよい。iPhone の OS がアプリを一時停止させても TCP 自体は応答し続けることがあるので、キープアライブだけでは「同じ iPhone の古い接続」が残る場合がある。その場合は §4.7 の同一端末の置き換えで解決する。iPhone は SHOULD 自分でも TCP キープアライブ、または WebSocket ping を使って Mac 側の消失を検出する。

**未確認ハンドシェイクの上限**: 「未確認ハンドシェイク」とは、TCP 接続を受理してから `confirm`（§4.4）を正しく復号するまでの接続をいう。

- `confirm` を通った接続（ACTIVE、BUSY、許可ダイアログ待ちなど）は上限に**数えない**。
- 未確認ハンドシェイクは Mac 全体で**8本まで**。新しい接続を受理したとき既に8本あれば、新しい接続を拒むのではなく、**最も古い未確認ハンドシェイクを何も送らずに閉じて**新しい接続を受け入れる。
- 同じ送信元 IP アドレスからの未確認ハンドシェイクは**2本まで**。3本目を受理したら、その IP の最も古い未確認ハンドシェイクを何も送らずに閉じる。
- TCP 受理から `confirm` 復号までの合計時間は**5秒まで**（§4.9）。超えたら何も送らずに閉じる。
- 追い出し・5秒超過で閉じた接続が「進行中の `pair` ハンドシェイク」（§4.2）だった場合は進行中を解除する（消費した予算は戻らない）。
- 正規の iPhone のハンドシェイクは LAN 上で通常100ミリ秒以内に終わるので、第三者が遅い接続を並べても追い出されるのは古いほうであり、正規の接続は完了できる。

### 2.1 発見（参考）

本書の暗号処理とは独立だが、相互運用のため記す。

- Bonjour サービス型 `_remodeck._tcp`。サービス名は Mac のコンピュータ名。TXT レコード `v=1`、`id=<macId>`（§3.3）。
- QR: `remodeck://<IP>:<port>?id=<macId>`。
- Bonjour の TXT は誰でも偽装できるので、`id` は認証ではなく「どの Mac か」の目印にすぎない。

---

## 3. 鍵と符号化

### 3.1 鍵

| 名前 | 種類 | 寿命 | 保存場所 |
|---|---|---|---|
| `s_i` | X25519 鍵ペア | iPhone の長期鍵（アプリ導入から削除まで） | iPhone Keychain |
| `e_i` | X25519 鍵ペア | 1接続限り | メモリのみ |
| `s_m` | X25519 鍵ペア | Mac の長期鍵 | Mac Keychain |
| `e_m` | X25519 鍵ペア | 1接続限り | メモリのみ |

- 公開鍵は RFC 7748 の32バイト生表現（u 座標、little-endian）。CryptoKit では `Curve25519.KeyAgreement.PublicKey.rawRepresentation`、Dart `cryptography` では `SimplePublicKey.bytes`。
- 使い捨て鍵は接続ごとに MUST 新しく生成し、MUST 再利用しない。iPhone は `e_i` を `hello` を送る前に、Mac は `e_m` を `hello_ack` を送る前に生成する。鍵導出（§4.5）が済んだら秘密鍵を破棄する。
- 秘密鍵は32バイトの乱数。CryptoKit / `cryptography` の生成関数をそのまま使う（独自のクランプ処理は書かない。両ライブラリが内部で行う）。
- **公開鍵の正規形**: 相手から受け取った公開鍵（`hello_ack` の `s`・`e`、`reveal` の `s`・`e`）は、32バイトを little-endian の整数 `u` と見て、**最上位ビットが0（`byte[31] & 0x80 == 0`）かつ `u < p`（`p = 2^255 − 19`）** でなければ MUST 拒否する。`u ≥ p` となるのは `byte[31] == 0x7f`、`byte[1..30]` がすべて `0xff`、`byte[0] ≥ 0xed` の場合だけ。これにより同じ点を表す別のバイト列が存在しなくなり、`macId`・`TrustedDevice.id`・`commit`・`th` は常に一意の32バイトから計算される。自分で生成した公開鍵は常に正規形。

### 3.2 base64

JSON に入るバイナリはすべて **標準 base64（RFC 4648 §4、アルファベット `A–Z a–z 0–9 + /`、`=` パディングあり、改行なし）**。URL-safe 版は使わない。32バイトの値は常に44文字で末尾が `=` 1個になる。

受信側は、base64 として不正な値・デコード後が32バイトでない値を MUST 拒否する。さらに、デコードしたバイト列を再エンコードした結果が受け取った文字列と一致しない値（未使用ビットが0でない等の非正規形）も MUST 拒否する。

### 3.3 Mac の識別子 `macId`

```
macId = hex( SHA-256( s_m.pub )[0..8] )      // 先頭8バイト → 小文字16進16文字
```

例: `s_m.pub = 7b0d47d9…cb8a1b14`（§9）→ `macId = 19bd195f8fa9ecb9`。

`macId` は表示用・照合用の識別子であり秘密ではない。iPhone 側で Mac を見分けるキーとしても使う。Mac が保存する iPhone の識別子 `TrustedDevice.id` も同じ式を `s_i.pub` に適用したもの。

---

## 4. ハンドシェイク

### 4.1 ① `hello`（iPhone → Mac、平文テキストフレーム）

```json
{"type":"hello","v":1,"mode":"pair","name":"iPhone 15 Pro","commit":"<base64(SHA-256(s_i.pub || e_i.pub))>"}
```

| フィールド | 型 | 内容 |
|---|---|---|
| `type` | string | `"hello"` |
| `v` | integer | プロトコルバージョン。本書は `1` |
| `mode` | string | `"pair"`（初回ペアリング、Mac に許可ダイアログを出す）または `"resume"`（許可済みとして再接続） |
| `name` | string | iPhone の表示名（**UTF-16 コード単位で 1〜64**。Dart の `String.length`、Swift の `name.utf16.count`。Mac の許可ダイアログ・メニューに出る） |
| `commit` | string | `SHA-256(s_i.pub || e_i.pub)`（32+32=64バイトの入力、32バイトの出力）の base64 |

- iPhone は WebSocket 接続後 MUST 最初にこれを送る。この時点で `e_i` は生成済み・固定であり、以後変えてはならない。
- JSON のキーの順序・空白は自由。ただし `th`（§4.5）は**実際に送受信したテキストフレームのペイロードのバイト列そのもの**で計算するので、送信側は送ったバイト列を、受信側は受け取ったバイト列を（再シリアライズせずに）保持する。
- 未知のフィールドは無視する。
- **表示名の無害化**: Mac は `name` を表示・保存する前に、Unicode の一般カテゴリ Cc（制御文字）と Cf（書式文字。双方向制御 U+202A–202E・U+2066–2069、ゼロ幅文字など）を MUST 取り除き（例外: 絵文字の結合に使う U+200D ZERO WIDTH JOINER は残す）、空白類の連続（タブ・改行・全角空白など）を半角空白1つにまとめ、前後の空白を除く。長さの検査（1〜64）は受け取った `name` そのものに対して行い、無害化の結果が空なら `protocol_error`。許可ダイアログ・メニュー・`busy.holder`・保存する `TrustedDevice.name` はすべて無害化後の名前を使う。`th`（§4.5）には受け取ったバイト列をそのまま使う（無害化は表示用であり、署名対象を変えない）。iPhone は表示名に制御文字を入れないことが SHOULD。

### 4.2 ② `hello_ack`（Mac → iPhone、平文テキストフレーム）

```json
{"type":"hello_ack","v":1,"name":"MacBook Pro","os":"macos","id":"19bd195f8fa9ecb9","s":"<s_m.pub base64>","e":"<e_m.pub base64>"}
```

| フィールド | 型 | 内容 |
|---|---|---|
| `type` | string | `"hello_ack"` |
| `v` | integer | `1` |
| `name` | string | Mac の名前（コンピュータ名） |
| `os` | string | `"macos"` |
| `id` | string | `macId`（§3.3） |
| `s` | string | `s_m` の公開鍵（base64） |
| `e` | string | `e_m` の公開鍵（base64） |

Mac が `hello` を受けたときの検査（この順）:

1. テキストフレームでない、JSON として不正、`type != "hello"`、必須フィールド欠落・型違い → 平文 `{"type":"error","code":"protocol_error"}` を送って切断。
2. `v != 1` → 平文 `{"type":"error","code":"version_mismatch","min":1}` を送って切断（`min` はこの Mac が受け付ける最小のバージョン）。
3. `mode` が `pair` / `resume` 以外、`commit` が §3.2 に反する（32バイトでない等）、`name` が UTF-16 で 1〜64 コード単位でない、または無害化（§4.1）すると空になる → `protocol_error`。
4. `mode == "pair"` の場合のみ（**ペアリング予算**、§4.6）:
   - 別の `pair` ハンドシェイクが進行中 → 平文 `{"type":"error","code":"busy_pairing"}` を送って切断。
   - 直近60秒間に `hello_ack` を返した `pair` ハンドシェイクが既に10件ある → 平文 `{"type":"error","code":"pairing_limited"}` を送って切断。
   - どちらでもなければ、この時点で予算を1件消費し（時刻を記録）、この接続を「進行中の `pair` ハンドシェイク」とする。
5. `e_m` を生成し、`hello_ack` を送る。

「進行中の `pair` ハンドシェイク」は Mac 全体で同時に**1件まで**。`hello_ack` を送った時点から、許可ダイアログが閉じる（許可・拒否・タイムアウト）か、ハンドシェイクの失敗・切断で接続が終わるまで続く。`resume` のハンドシェイクはこの予算の対象外。

この段階では Mac は許可ダイアログを出さず、操作枠にも触れず、画面上の表示も変えない（予算の消費は内部の記録のみ）。

### 4.3 ③ `reveal`（iPhone → Mac、平文テキストフレーム）

```json
{"type":"reveal","s":"<s_i.pub base64>","e":"<e_i.pub base64>"}
```

- JSON のキーの順序・空白は自由。未知のフィールドは無視する。`reveal` のテキストそのものは `th` に入らない（`th` に入るのはデコードした鍵の生バイト。§4.5）。
- `s`・`e` は §3.2 の厳格なデコード（正規形の標準 base64、ちょうど32バイト）に通らなければならない。

iPhone が `hello_ack` を受けたときの検査（違反なら何も送らずに切断）:

- JSON として正しく `type == "hello_ack"`、`v == 1`、`s`・`e` が §3.2 に合い、§3.1 の正規形の公開鍵である。
- `id == hex(SHA-256(s)[0..8])`。
- `resume` の場合: `s` が、その Mac について保存済みの公開鍵と**バイト単位で一致**すること。違えば切断し「Mac の識別情報が変わりました」と警告を出す（`macIdentityChanged`）。新しい鍵は MUST 受け入れない。**UI に「新しい鍵を受け入れる」「このまま接続する」といった選択肢を出してはならない**。保存済みの Mac の鍵を置き換える方法は、ユーザーがその Mac を一度削除し、新たに `pair` を行って確認コードを照合することだけである。平文は誰でも偽造できるので、これは§7 の「平文の失敗」として扱い、自動再接続は続ける（本物の Mac につながれば成功する）。
- （SHOULD）接続先を Bonjour の TXT または QR の `id` で選んだ場合、`hello_ack.id` がそれと一致すること。
- §4.5 の DH 結果のいずれかが32バイトすべて `0x00` なら切断。

検査に通れば `reveal` を送り、§4.5 で鍵を導出し、続けて暗号化フレームで `confirm`（§4.4）を送る。`pair` なら SAS を表示する。

`hello_ack` の代わりに平文の `{"type":"error",...}` が来た場合は §7 に従う。

Mac が `reveal` を受けたときの検査（この順）。**いずれかに違反したら何も送らずに切断する**:

1. テキストフレームであり、JSON として正しく `type == "reveal"`、`s`・`e` が §3.2 の厳格なデコードでちょうど32バイトになり、§3.1 の正規形の公開鍵である。
2. `SHA-256(s || e)`（デコード後の生バイト64バイト）が `hello.commit` のデコード結果と一致する。
3. §4.5 の DH を計算し、3つの結果のいずれも全ゼロでない（小位数点による攻撃の防止）。

通れば §4.5 で鍵と SAS を導出し、`confirm` を待つ。

### 4.4 ④ `confirm`（iPhone → Mac、最初の暗号化フレーム）

```json
{"type":"confirm"}
```

- iPhone は `reveal` の直後に、`k_i2r`・counter `0` の暗号化フレーム（§5）でこれを送る。iPhone→Mac 方向の最初のフレームは常に `confirm`。
- Mac は `reveal` の後に受け取った最初のフレームがバイナリフレームで、counter が `0` で、`k_i2r` で復号でき、平文が `type == "confirm"` の JSON であることを MUST 確かめる。違えば何も送らずに切断する。
- **Mac は `confirm` を復号できるまで、目に見えることを何もしない**: `connected` を送らない、許可ダイアログを出さない、操作枠を確保しない、メニューの表示を変えない、鍵ごとの拒否回数を数えない。
- ただし `pair` のペアリング予算（§4.2 手順4）は `confirm` を待たず、`hello_ack` を送った時点で消費済みである。`confirm` の前に接続を捨てても予算は戻らない。SAS の総当たりに対する安全性はこの予算に基づく（§4.6）。`confirm` は総当たり対策ではなく、なりすまし接続が表示や操作枠に影響しないようにするためのもの。
- `confirm` を正しく作れるのは `s_i`・`e_i` の秘密鍵を持つ相手だけなので、これが iPhone 側の鍵確認になる。

### 4.5 鍵導出

DH は X25519（RFC 7748）。各結果は32バイト。

**iPhone から見た計算（`hello_ack` 受信後）:**

```
ee = X25519(e_i.priv, e_m.pub)
es = X25519(e_i.priv, s_m.pub)
se = X25519(s_i.priv, e_m.pub)
```

**Mac から見た計算（`reveal` 受信後。同じ値になる）:**

```
ee = X25519(e_m.priv, e_i.pub)
es = X25519(s_m.priv, e_i.pub)
se = X25519(e_m.priv, s_i.pub)
```

名前の `es` は「initiator の ephemeral × responder の static」、`se` は「initiator の static × responder の ephemeral」を意味する。**連結順は両者とも必ず `ee || es || se`**。

```
ikm  = ee || es || se                                   // 96 バイト
salt = UTF-8("RemoDeck/v1")                             // 11 バイト: 52 65 6d 6f 44 65 63 6b 2f 76 31
th   = SHA-256( hello_bytes || hello_ack_bytes || s_i.pub || e_i.pub )   // 32 バイト
          // hello_bytes / hello_ack_bytes は ①② のテキストフレームのペイロード（UTF-8）そのもの
          // s_i.pub / e_i.pub は reveal をデコードした生の公開鍵（各32バイト）。reveal のテキストは入れない

okm   = HKDF-SHA256(ikm, salt, info = UTF-8("keys") || th, L = 64)   // info は 4+32 = 36 バイト
k_i2r = okm[0..32]      // iPhone → Mac 方向の鍵
k_r2i = okm[32..64]     // Mac → iPhone 方向の鍵

sas_raw = HKDF-SHA256(ikm, salt, info = UTF-8("sas") || th, L = 4)    // info は 3+32 = 35 バイト
sas     = 10進6桁ゼロ埋め( uint32_big_endian(sas_raw) mod 1_000_000 )
```

- HKDF は RFC 5869（Extract → Expand）。`salt` は Extract の salt、`info` は Expand の info。
- CryptoKit: `HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: ikm), salt: salt, info: info, outputByteCount: n)`。
- Dart: `Hkdf(hmac: Hmac.sha256(), outputLength: n).deriveKey(secretKey: SecretKey(ikm), nonce: salt, info: info)`（`cryptography` では salt を `nonce` 引数で渡す）。
- `sas` は文字列。表示時は `967 236` のように3桁ずつ区切ってよいが、値としては6文字の数字列。
- 鍵導出後、`e_i.priv` / `e_m.priv` と `ee`・`es`・`se`・`ikm` は MUST 破棄する（`pair` の許可待ちの間は `sas` 文字列だけ保持してよい）。

### 4.6 コミットメントが SAS の総当たりを防ぐ理由

SAS は6桁（100万通り）しかない。もし一方が**相手の使い捨て鍵を見た後で**自分の使い捨て鍵を選べるなら、中間者は鍵を作り直しながら SAS を計算し、両側の SAS が一致する鍵を約100万回の試行（今のコンピュータで数秒）で見つけられてしまう。

本プロトコルでは、各側が相手の使い捨て鍵を知る**前に**自分の使い捨て鍵を確定させる:

- iPhone は `hello` で `commit = SHA-256(s_i.pub || e_i.pub)` を送り、`e_i` を確定させる。Mac の `e_m` を見るのは `hello_ack` を受けた後だが、そのとき `e_i` はもう変えられない（変えれば `commit` と合わず Mac が切断する）。
- Mac は `hello_ack` で `e_m` を送るが、その時点で見ているのは `commit`（ハッシュ）だけで `e_i` は知らない。

中間者 A が iPhone と Mac の間に入る場合:

- **iPhone 側の接続**（A が Mac のふりをする）: A は `hello_ack'` で自分の鍵を送らなければ iPhone の `reveal` を受け取れない。`hello_ack'` を送る時点で A は `commit` しか知らず、`e_i` に応じて鍵を選ぶことができない。
- **Mac 側の接続**（A が iPhone のふりをする）: A は `hello'` の `commit'` で自分の鍵を確定させてからでないと `e_m` を見られない。`e_m` を見た後に A が送るのは `reveal'` だけだが、その中の鍵は `commit'` で固定されている。`th` に入るのはデコードした鍵の生バイトであり `reveal'` のテキストではないので、空白・キー順・未知フィールドを変えても `th` は変わらない。

`th` に入る平文テキスト（`hello`・`hello_ack`）は総当たりの手段にならない。どちらも、それを送る側が相手側の使い捨て鍵を知る前に確定しているからである: `hello'` は `e_m` を見る前に、`hello_ack'` は `e_i` を見る前に送られる（A が `hello_ack'` の段階で知っているのは `commit` だけ）。A が自由に変えられるテキストは、相手の鍵が分かる前に固定されてしまう。

したがって、1回の `pair` ハンドシェイクで中間者が両側の SAS を一致させられる確率は約 1/1,000,000 である。

**Mac 側での試行回数の制限（ペアリング予算）**: コミットメントだけでは、中間者が Mac に何度も `pair` ハンドシェイクを開き、毎回新しい `e_m` から Mac 側の SAS を計算して、iPhone 側の SAS と一致しなかったものを `confirm` を送らずに黙って捨てる、という試行は防げない（`confirm` 前の Mac は何も表示しないので、ユーザーは気づかない）。これを防ぐのが §4.2 手順4 のペアリング予算である:

- `pair` の `hello_ack`（すなわち新しい `e_m`、つまり Mac 側 SAS の候補1つ）は、`hello_ack` を送った時点で予算を消費する。60秒あたり最大10件、同時に1件まで。
- 中間者が1回のペアリング（iPhone 側の待ち70秒）の間に得られる Mac 側 SAS の候補は高々20個（60秒の窓が70秒の間に一度ずれる分を含む）で、成功確率は約 2×10⁻⁵ 以下に抑えられる。予算は鍵によらず Mac 全体で数えるので、`s_i` や `commit` を変えても回避できない。
- `resume` のハンドシェイクは予算の対象外だが、総当たりには使えない。`mode` は `hello` のバイト列として `th` に入っているので、`resume` のハンドシェイクから得られる SAS は `pair` のものとは無関係であり、Mac は `resume` のハンドシェイクで許可ダイアログを出すことも SAS を表示することも決してない（§4.7）。
- iPhone 側では、中間者は iPhone の `pair` ハンドシェイク1回につき1候補しか得られない。iPhone は `pair` を自動では再試行しない（ユーザーの操作でのみ開始する）。

**SAS の偏り**: `uint32 mod 1_000_000` は 2^32 が 10^6 で割り切れないため、0〜967295 の値が他より 1/4294 だけ出やすい。確率の差は 2.4×10⁻¹⁰ 程度で、上の評価に影響しない。

> 注意: `th` に `reveal` のテキストを入れてはならない。入れると中間者は `e_m` と SAS1 を知った後で `reveal'` の空白や未知フィールドを変えて `th` を変え、SAS を総当たりできてしまう。

### 4.7 Mac の最初の暗号化メッセージ

`confirm` を正しく受け取った後で、Mac は §5 の暗号化フレームで**最初のメッセージ**（Mac→iPhone counter `0`）を送る。

| 条件 | Mac が送るもの | その後 |
|---|---|---|
| `resume`、`s_i` が許可済み、操作枠が空き | `connected` | 接続中（ACTIVE） |
| `resume`、`s_i` が許可済み、操作枠を**同じ端末**（同じ `TrustedDevice.id`）の古い接続が使用中 | `connected`（古い接続は下記のとおり黙って置き換える。`busy` は送らない） | 接続中（ACTIVE） |
| `resume`、`s_i` が許可済み、**他の端末**が使用中 | `busy` | `takeover` 待ち（§4.8） |
| `resume`、`s_i` を知らない（未許可・取り消し済み） | `{"type":"error","code":"not_paired"}` | 切断 |
| `pair`、鍵ごとの回数制限に該当（下記） | `pair_result`（`approved:false`, `reason:"rate_limited"`） | 切断 |
| `pair`、上記以外 | （許可ダイアログを表示。最長60秒）→ `pair_result` | 下表 |

`pair` のダイアログの結果:

| 結果 | Mac が送るもの | その後 |
|---|---|---|
| 「許可」 | `pair_result`（`approved:true`, `reason:null`）、続けて `connected`（枠が空き、または同じ端末の古い接続が使用中）または `busy`（他の端末が使用中） | `s_i` を許可済み端末として `name` と共に保存 |
| 「拒否」 | `pair_result`（`approved:false`, `reason:"denied"`） | 切断。その `s_i` の拒否回数を記録 |
| 60秒経過 | `pair_result`（`approved:false`, `reason:"timeout"`） | ダイアログを閉じて切断 |
| 待機中に iPhone が切断 | （送らない） | ダイアログを閉じる |

- `pair` では Mac は、その `s_i` が既に許可済みであっても MUST ダイアログを出す。
- ダイアログには `hello.name` と `sas` を表示する。iPhone も `confirm` 送信後すぐ同じ `sas` を表示し「Mac で許可してください」と案内する。ユーザーは両画面の数字が一致することを確かめてから Mac で「許可」を押す。
- **回数制限**:
  1. **鍵ごと**（`confirm` 後に判定）: 同じ `s_i` が60秒以内に3回「拒否」されたら、以後60秒はその `s_i` の `pair` に `pair_result(false,"rate_limited")` を返して断る。
  2. **全体・同時1件**（`hello` の時点で判定、§4.2 手順4）: 平文の `pairing_limited` / `busy_pairing` で断る。`confirm` まで進んだ `pair` は既にこの検査を通っている。
- 許可ダイアログが閉じたら（どの結果でも）、またはダイアログ前に `pair` ハンドシェイクが終わったら、「進行中の `pair` ハンドシェイク」を解除する。
- iPhone は `pair_result(approved:true)` を受けた時点で `s_m.pub`、`macId`、`hello_ack.name` を許可済み Mac として保存する。
- `resume` で許可済みのとき、Mac は保存済み端末名を `hello.name` で更新してよい。
- **同じ端末の再接続（黙った置き換え）**: 端末の同一性は `TrustedDevice.id`（`s_i.pub` から §3.3 の式で計算）で判定する。確認済みになった新しい接続（`resume` の `confirm` 後、または `pair` の許可後）の端末が、操作枠を持っている ACTIVE の接続と同じ端末なら、Mac は MUST `busy` を送らずに置き換える: 古い接続には暗号化された `{"type":"error","code":"taken_over"}` を送って閉じ（その接続で押されたままのマウスボタン・キーは離す）、新しい接続に `connected` を送る。Wi-Fi の切断やスリープの後、TCP の切断に気づく前の古い接続が残っていても、iPhone が自分の名前で `busy` を受けて締め出されないようにするためである。Mac のメニューは「接続中」のまま（切断→接続の表示を挟まない）。古い接続側で `taken_over` を受けた iPhone は、それが既に捨てた（新しい接続に置き換えた）接続ならこれを無視する。名前が同じでも鍵が違う端末は別の端末であり、`busy` になる。
- **アクセシビリティ権限**: `connected` を送った時点で Mac にアクセシビリティ権限がなければ、Mac は `connected` の直後に `{"type":"error","code":"mac_permission_missing"}`（暗号化、切断しない）を送る（§6.1）。

### 4.8 使用中（busy）と交代（takeover）

操作できる iPhone は Mac 1台につき同時に1台。

```
 iPhone B                         Mac                          iPhone A（使用中）
    │ ── hello / hello_ack / reveal ─▶ │                             │
    │ ── confirm (暗号化) ───────────▶ │                             │
    │ ◀── {"type":"busy","holder":"iPhone A"} (暗号化)               │
    │   「iPhone A が使用中です。切り替えますか？」                    │
    │ ── {"type":"takeover"} (暗号化) ▶ │                              │
    │                               │ ── {"type":"error","code":"taken_over"} ─▶ │ 切断
    │ ◀── {"type":"connected",...}  │                                 │
```

- `busy` を受けた iPhone は、交代するなら `takeover` を送る。交代しないなら切断する。
- Mac は `busy` 送信後60秒以内に `takeover` が来なければ切断する。`busy` 状態で `takeover` 以外のメッセージが来たら切断する。
- `takeover` を受けた Mac は、使用中の端末に `taken_over` を送ってその接続を閉じ、新しい端末に `connected` を送る。
- `taken_over` を受けた iPhone は自動再接続しない（「別の端末に切り替えられました」と表示）。ただし、既に捨てた古い接続で受けた `taken_over` は無視する（§4.7 の同じ端末の置き換え）。
- `busy` になるのは**他の端末**が使用中のときだけ。同じ端末（同じ `TrustedDevice.id`）の古い接続が枠を持っている場合は、`busy` も `takeover` も経ずに §4.7 の黙った置き換えになる。

### 4.9 タイムアウト一覧

| 誰が | 何を待つ | 上限 | 超えたら |
|---|---|---|---|
| iPhone | WebSocket 接続の確立 | 5秒 | `unreachable` |
| Mac | TCP 受理から `confirm` の復号まで（`hello`・`reveal`・`confirm` の待ちをすべて含む合計） | **5秒** | 何も送らずに切断 |
| iPhone | `hello` 送信後の `hello_ack` | 5秒 | 切断（平文の失敗） |
| iPhone | `resume`: `confirm` 送信後の最初の暗号化メッセージ | 10秒 | 切断 |
| Mac | `pair` の許可（ダイアログ） | **60秒** | `pair_result(false,"timeout")` |
| iPhone | `pair`: `confirm` 送信後の `pair_result` | 70秒（60秒＋余裕） | `timeout` として失敗 |
| Mac | `busy` 送信後の `takeover` | 60秒 | 切断 |

---

## 5. 暗号化フレーム

### 5.1 形式

ハンドシェイク後の WebSocket バイナリフレーム1つ = メッセージ1つ。

```
 0                   8                                         N-16            N
 ├───────────────────┼─────────────────────────────────────────┼───────────────┤
 │ counter (8 B, BE) │ ciphertext (平文と同じ長さ)             │ tag (16 B)    │
 └───────────────────┴─────────────────────────────────────────┴───────────────┘
```

- 暗号: **ChaCha20-Poly1305**（RFC 8439 の AEAD、鍵32バイト、nonce 12バイト、tag 16バイト）。
- 鍵: iPhone → Mac は `k_i2r`、Mac → iPhone は `k_r2i`。
- nonce: `00 00 00 00 || counter(8バイト big-endian)`（12バイト）。
- AAD: なし（空）。
- 平文: メッセージの JSON を UTF-8 にしたもの（§6）。
- フレーム全長 `N = 8 + len(平文) + 16` は MUST 65536 以下。よって平文は最大 65512 バイト。送信側はこれを超えるメッセージを送ってはならない（`clipboard_sync` などは送らずに捨てる）。

ライブラリ上の注意:

- CryptoKit の `ChaChaPoly.seal(...).combined` は `nonce || ciphertext || tag` なので、そのまま送らない。`ciphertext || tag` の部分に counter を前置する。受信時は `ChaChaPoly.SealedBox(nonce:ciphertext:tag:)` で組み立てる。
- Dart `cryptography` の `Chacha20.poly1305Aead()` は `SecretBox(cipherText, nonce:, mac:)`。`cipherText || mac.bytes` に counter を前置する。

### 5.2 counter の規則

- 方向ごと・接続ごとに独立。両方向とも `0` から始まる。
- 送信側は1フレーム送るごとに MUST ちょうど 1 増やす。同じ鍵で同じ counter を2度使ってはならない。`2^64 − 1` に達したら送らずに切断する。
- 受信側は、その方向で次に受け取るべき counter（最初は `0`、受理するたびに +1）を覚えておき、**counter がそれと完全に一致しないフレームを MUST 拒否して切断**する（WebSocket は TCP 上で順序が保証されるので、正しい相手なら欠番・逆順は起きない）。
- counter の検査の後に復号し、tag の検証に失敗したフレームも MUST 拒否して切断する。
- 拒否したフレームの平文を使ってはならない。復号失敗・counter 違反のときは `error` を送らず、ただちに WebSocket を閉じる。
- 24 バイト（counter 8 + tag 16）より短いバイナリフレームも拒否して切断する。

### 5.3 counter の例

- iPhone→Mac: `confirm` が `0`。`busy` を受けて送る `takeover` が `1`。または `connected` 後の最初の制御メッセージが `1`。
- Mac→iPhone: `resume` で許可済み・空きなら `connected` が `0`。`pair` の許可時は `pair_result` が `0`、続く `connected`（または `busy`）が `1`。

---

## 6. 暗号化後のメッセージ

すべて JSON オブジェクトで、`type` フィールドを持つ。未知のフィールドは無視する。

### 6.1 Mac → iPhone

| type | フィールド | 送る時 |
|---|---|---|
| `connected` | `name`: string（Mac 名）、`os`: `"macos"` | 操作開始が許されたとき |
| `pair_result` | `approved`: bool、`reason`: `"denied"` \| `"timeout"` \| `"rate_limited"` \| `null` | `pair` の結果 |
| `busy` | `holder`: string（使用中の端末名） | 他の端末が使用中 |
| `error` | `code`: string（§7） | 切断の直前。例外: `mac_permission_missing` は切断しない（下記） |
| `pong` | なし | `ping` への応答 |
| `clipboard_sync` | `text`: string | Mac のクリップボードが変わったとき（接続中のみ） |
| `mac_permission_ok` | なし | `mac_permission_missing` を送った後、アクセシビリティ権限が戻ったとき（ACTIVE のみ） |

```json
{"type":"connected","name":"MacBook Pro","os":"macos"}
{"type":"pair_result","approved":false,"reason":"denied"}
{"type":"busy","holder":"iPhone 15 Pro"}
{"type":"error","code":"mac_permission_missing"}
{"type":"mac_permission_ok"}
```

**アクセシビリティ権限の通知**（ACTIVE のみ、暗号化、どちらも切断しない・最終的な失敗ではない）:

- Mac は入力の注入に macOS のアクセシビリティ権限を必要とする。権限がない間に受けた入力メッセージ（`mouse_*`・`scroll`・`key_*`・`text_input`・`media`）は MUST 捨てる（後で再生しない）。`ping` と `clipboard_sync` は影響を受けない。
- Mac は、権限がないことを `{"type":"error","code":"mac_permission_missing"}` で、戻ったことを `{"type":"mac_permission_ok"}` で知らせる。どちらも **ACTIVE の接続ごとに、権限の状態が変わるたびに1回だけ** 送る。入力メッセージごとには送らない（`mouse_move` は毎秒100回以上来る）。
- 送る時: (1) `connected` の直後、その時点で権限がなければ `mac_permission_missing`。(2) ACTIVE 中に権限が失われたら `mac_permission_missing`、戻ったら `mac_permission_ok`（直前に `mac_permission_missing` を送っていた場合だけ）。権限の変化を Mac が検出する前に入力が届いた場合は、その入力の処理時に送ってよい（それでも変化1回につき1通）。
- iPhone は `mac_permission_missing` を受けたら「Mac でアクセシビリティを許可してください」のような案内を出し、接続は保ったまま、`mac_permission_ok` を受けたら案内を消す。再接続や再試行はしない。

### 6.2 iPhone → Mac

- `confirm` は最初の暗号化フレームとしてだけ送る（§4.4）。それ以外の位置で受けた Mac は `protocol_error` で切断する。
- `takeover` は `busy` を受けた後でだけ送れる。
- それ以外は `connected` を受けた後（ACTIVE 状態）でだけ送れる。ACTIVE より前にそれらを受けた Mac は `protocol_error` で切断する。アプリ層の `ping` も同じで、`connected` 前（許可ダイアログ待ち・`busy` 後の `takeover` 待ち）に送ってはならず、受けた Mac は `protocol_error` で切断する（`busy` 中は `takeover` 以外のすべてが切断の理由になる。§4.8）。`connected` 前の生存確認には WebSocket の ping 制御フレーム（いつでも可。Mac が自動で pong を返す）か TCP キープアライブを使う。

| type | フィールド | 意味 |
|---|---|---|
| `confirm` | なし | 鍵確認（§4.4） |
| `takeover` | なし | `busy` 後の交代要求（§4.8） |
| `mouse_move` | `dx`, `dy`: number | カーソルの相対移動（ポイント） |
| `mouse_click` | `button` | クリック |
| `mouse_double_click` | `button` | ダブルクリック |
| `mouse_down` | `button` | ボタンを押す（ドラッグ開始） |
| `mouse_up` | `button` | ボタンを離す（ドラッグ終了） |
| `scroll` | `dx`, `dy`: number | スクロール量（v0.1 と同じ意味） |
| `key_press` | `key`: string | キー1つを押して離す |
| `key_combo` | `keys`: string[] | 先頭から順に押し、逆順に離す（例: `["cmd","c"]`） |
| `text_input` | `text`: string | 文字列を入力（日本語可） |
| `media` | `action` | メディアキー |
| `clipboard_sync` | `text`: string | iPhone のクリップボードを Mac に反映 |
| `ping` | なし | Mac は `pong` を返す |

- `button`: `"left"` \| `"right"` \| `"middle"`。
- `media.action`: `"play_pause"` \| `"next"` \| `"previous"` \| `"volume_up"` \| `"volume_down"` \| `"mute"`。
- v0.1 にあった `auth` は廃止。Mac は ACTIVE 中に未知の `type`、不正な値（未知のキー名など）を受けたら、そのメッセージを無視する（切断しない）。

```json
{"type":"mouse_move","dx":12.5,"dy":-3.2}
{"type":"key_combo","keys":["cmd","shift","4"]}
{"type":"text_input","text":"こんにちは"}
{"type":"media","action":"volume_up"}
```

### 6.3 キー名

`key_press.key` と `key_combo.keys[]` に使える名前:

- **1文字**: 長さ1の文字列（例: `"a"`, `"4"`, `"/"`）は、**US 配列（ANSI）でその文字をシフトなしで入力する物理キー**を意味する: `a`〜`z`、`0`〜`9`、`` ` `` `-` `=` `[` `]` `\` `;` `'` `,` `.` `/`。大文字（`"A"`）は同じ物理キー（`a`）として扱い、シフトは付かない。シフトで入力する記号（`"!"`、`"?"`、`"@"` など）や US 配列にない文字（`"ä"`、`"あ"` など）はキー名ではなく、不正な値として無視される（§6.2）。Mac の実際のキーボード配列が US 以外でも、送られるのは同じ位置の物理キーなので、出る文字は配列によって変わりうる。**文字列（記号・大文字・日本語を含む）を入力するには `text_input` を使う**。`key_press` / `key_combo` はショートカット（`["cmd","c"]`、`["shift","1"]` など）や特殊キーのためのもの。
- **特殊キー**（v0.1 の `SPECIAL_KEYS` を継承）:
  `enter`, `tab`, `esc`, `escape`（= `esc`）, `backspace`, `delete`, `space`,
  `up`, `down`, `left`, `right`, `home`, `end`, `page_up`, `page_down`,
  `ctrl`, `alt`, `shift`, `cmd`, `super`（= `cmd`）,
  `f1` 〜 `f12`
- **v1 で追加**:
  `opt`（= `alt`、⌥）, `fn`, `mission_control`（Mission Control を開く）, `app_switch`（アプリ切替 = ⌘Tab 相当）
- 修飾キーは `cmd`（⌘）, `opt`/`alt`（⌥）, `ctrl`（⌃）, `shift`（⇧）, `fn`。
- `backspace` は Mac の delete（⌫）、`delete` は前方削除（⌦）。

---

## 7. エラーと切断

`error` メッセージの形: `{"type":"error","code":"<code>"}`（`version_mismatch` のみ `min` 付き）。

| code | 平文/暗号化 | 送る側 | 意味 | iPhone の扱い |
|---|---|---|---|---|
| `version_mismatch` | 平文（`hello_ack` の代わり） | Mac | `hello.v` を扱えない。`min` は受け付ける最小バージョン | 「Mac アプリ（または iPhone アプリ）を更新してください」と表示（平文の失敗） |
| `protocol_error` | `hello` の検査では平文、`confirm` 後は暗号化 | Mac | 形式違反 | 失敗として表示 |
| `busy_pairing` | 平文（`hello_ack` の代わり） | Mac | 別の `pair` ハンドシェイクが進行中（`pair` のみ） | 「Mac で別の接続を確認中です」と表示（平文の失敗） |
| `pairing_limited` | 平文（`hello_ack` の代わり） | Mac | ペアリング予算（60秒に10件）を使い切った（`pair` のみ）。暗号化後の `pair_result.reason:"rate_limited"`（鍵ごとの制限）とは別物 | 「しばらく待ってから再度お試しください」と表示（平文の失敗） |
| `not_paired` | 暗号化（Mac の最初のメッセージ） | Mac | `resume` だが許可済みでない（取り消された） | 「この Mac での許可が取り消されました」。再試行しない、ペアリングからやり直せるようにする |
| `taken_over` | 暗号化 | Mac | 別の端末に交代された、または同じ端末の新しい接続に置き換えられた（§4.7） | 再試行しない（既に捨てた接続で受けたものは無視） |
| `mac_permission_missing` | 暗号化（ACTIVE のみ） | Mac | Mac にアクセシビリティ権限がなく、入力を捨てている（§6.1）。**切断しない** | 案内を表示し、接続は保つ。`mac_permission_ok` で案内を消す。最終的な失敗ではない |

- `error` を送った側はその直後に WebSocket を閉じる。**唯一の例外は `mac_permission_missing`** で、これは通知であり接続は続く（§6.1）。
- **平文の失敗は認証されていない**: ハンドシェイク中の平文 `error`（`version_mismatch`・`protocol_error`・`busy_pairing`・`pairing_limited`）、`hello_ack` の検査失敗（`macIdentityChanged` を含む）、切断・タイムアウトは、同じ LAN の第三者が偽造・誘発できる。iPhone は `resume` 中にこれらを受けたら理由を表示してよいが、**自動再接続を止めてはならない**（通常の間隔で再試行を続ける）。`pair` は元々自動再試行しないので、理由を表示して終わる。
- **最終的な失敗として扱ってよいのは、暗号化チャネル内（`k_r2i` で正しく復号できたフレーム）で受け取ったものだけ**: `not_paired`、`taken_over`、`pair_result(approved:false, ...)`。`mac_permission_missing` は暗号化されていても最終的な失敗ではない。
- 次の場合は `error` を送らずに即切断する: `reveal` の検査失敗（形式・base64・commit 不一致・全ゼロ DH）、`confirm` の検査失敗、復号失敗、counter 違反、フレーム長超過、ハンドシェイク後のテキストフレーム、ハンドシェイク中の想定外のフレーム種別。
- iPhone は検査に失敗したとき（§4.3）は何も送らずに切断する。
- WebSocket の close code は参考情報（正常 1000、それ以外 1002/1008 等）で、受信側は理由の判断に使わない。

---

## 8. 状態遷移

### 8.1 Mac（接続ごと）

```
            WebSocket 受理（未確認ハンドシェイクとして数える。§2 の上限・追い出し）
            ※ 5秒は TCP 受理から confirm 復号までの合計
                 │
                 ▼
          ┌─────────────┐  5秒(※) / 不正 / v違い
          │ WAIT_HELLO  │ ───────────────────────▶ CLOSED（平文 error）
          └─────────────┘
                 │ hello 正常（pair なら予算判定: 進行中あり → 平文 busy_pairing、
                 │   60秒に10件超 → 平文 pairing_limited、いずれも CLOSED。通れば予算を消費）
                 │ → e_m 生成、hello_ack 送信
                 ▼
          ┌─────────────┐  5秒(※) / 形式違い / commit 不一致 / 全ゼロ DH
          │ WAIT_REVEAL │ ───────────────────────▶ CLOSED（何も送らない）
          └─────────────┘
                 │ reveal 正常 → 鍵・SAS 導出
                 ▼
          ┌──────────────┐ 5秒(※) / counter≠0 / 復号失敗 / confirm 以外
          │ WAIT_CONFIRM │ ──────────────────────▶ CLOSED（何も送らない）
          └──────────────┘
                 │ confirm 正常（ここまで画面表示・枠・回数カウントに一切触れない。未確認の数から外す）
        ┌────────┴──────────────────────────────┐
        │ mode=resume                           │ mode=pair
        ▼                                       ▼
  許可済み？ ──no──▶ error(not_paired) → CLOSED   鍵ごとの制限？ ──yes──▶ pair_result(false,rate_limited) → CLOSED
        │yes                                     │no
        │                                        ▼
        │                               ┌──────────────────┐  拒否 → pair_result(false,denied) → CLOSED
        │                               │ AWAIT_APPROVAL   │  60秒 → pair_result(false,timeout) → CLOSED
        │                               └──────────────────┘  切断 → ダイアログを閉じる → CLOSED
        │                                        │ 許可 → pair_result(true)、trust に保存
        ▼                                        ▼
       枠が空き？ ◀──────────────────────────────┘
        │yes（または同じ端末の古い接続が枠を持つ → 古い接続に error(taken_over) を送り切断、busy は送らない）
        │                        │no（他の端末が使用中）
        ▼                        ▼
   connected 送信           ┌──────────┐ 60秒 / takeover 以外 → CLOSED
        │                   │  BUSY    │
        │                   └──────────┘
        │                        │ takeover → 先の端末に error(taken_over) を送り切断
        │                        ▼
        │                   connected 送信
        ▼                        │
   ┌──────────┐ ◀────────────────┘
   │  ACTIVE  │  制御メッセージを入力に変換。ping → pong。
   └──────────┘  他端末の takeover、または同じ端末の新しい接続 → error(taken_over) → CLOSED
                 権限なし → error(mac_permission_missing)（変化ごとに1回、切断しない）、戻ったら mac_permission_ok
        │ 切断 → 枠を解放 → CLOSED
```

### 8.2 iPhone

```
 CONNECTING ──WebSocket 確立──▶ e_i 生成、hello(commit) 送信 ──▶ WAIT_HELLO_ACK
                                                  │ 平文 error（version_mismatch / busy_pairing / pairing_limited / protocol_error）→ 平文の失敗
                                                  │ 検査失敗 → 平文の失敗（resume の鍵不一致は macIdentityChanged の警告）
                                                  ▼ hello_ack 正常
                                    reveal 送信、鍵導出、confirm 送信（counter 0）
                       ┌──────── mode=resume ─────┴────── mode=pair ────────┐
                       ▼                                                     ▼
                 WAIT_FIRST（10秒）                               AWAIT_APPROVAL（SAS 表示、70秒）
                       │                                                     │ pair_result(false, r) → FAILED(denied/timeout/rateLimited)
                       │ error(not_paired) → FAILED(notPaired)              │ pair_result(true) → Mac を保存
                       │                                                     ▼
                       └──────────────▶ connected / busy を待つ ◀────────────┘
                                          │ busy → BUSY（ユーザーに確認）
                                          │          ├─ 切り替える → takeover 送信 → connected を待つ
                                          │          └─ やめる → 切断
                                          ▼ connected（os を記録）
                                       CONNECTED ── error(taken_over) → FAILED(takenOver)（既に捨てた接続で受けたものは無視）
                                          │ error(mac_permission_missing) → 案内を表示（接続は続く）
                                          │ mac_permission_ok → 案内を消す
                                          │
                                          └─ 通信断 → RECONNECTING（mode=resume で CONNECTING から）
```

`connected` を受けるまで（WAIT_FIRST・AWAIT_APPROVAL・BUSY）、iPhone はアプリ層の `ping` を送ってはならない（Mac は `protocol_error` で切断する。§6.2）。生存確認が要るなら WebSocket の ping 制御フレームを使う。

自動再接続の可否（計画B）: 暗号化チャネル内で受けた `denied`（`pair_result` の拒否・タイムアウト・鍵ごとの制限）/ `notPaired` / `takenOver` でだけ自動再接続を止める。平文の失敗（`versionMismatch`・`macIdentityChanged`・`busy_pairing`・`pairing_limited`・`protocol_error`）と切断・タイムアウトでは、理由を表示しつつ `resume` の自動再接続を続ける（§7）。`pair` は自動再試行しない。

---

## 9. バイト単位の例

以下は**説明用の固定鍵**（秘密鍵 = 同じバイトを32個並べたもの）で計算した実際の値。実装の正誤確認には `protocol/test-vectors.json` を使うが、この例も同じ規則で計算されているので一致しなければならない。

`test-vectors.json` の構成:

- `cases`（正常系、3件。先頭が本節の例）: 4つの秘密鍵と公開鍵、`commit`、`hello`・`hello_ack`・`reveal` の正確なテキスト、`mac_id`（`hello_ack.id` と同じ）、`th`、`i2r_key`・`r2i_key`、`sas`、各方向 counter 0・1 のフレーム。
- `negative_cases`（異常系）: 必ず拒否しなければならない入力。§9.5。

### 9.1 鍵

| 鍵 | 秘密鍵 | 公開鍵（hex） |
|---|---|---|
| `s_i` | `11` × 32 | `7b4e909bbe7ffe44c465a220037d608ee35897d31ef972f07f74892cb0f73f13` |
| `e_i` | `22` × 32 | `0faa684ed28867b97f4a6a2dee5df8ce974e76b7018e3f22a1c4cf2678570f20` |
| `s_m` | `33` × 32 | `7b0d47d93427f8311160781c7c733fd89f88970aef490d8aa0ee19a4cb8a1b14` |
| `e_m` | `44` × 32 | `ff2ee45601ec1b67310c7790404585ae697331eee1c1f8cf2419731c1fff3e6b` |

```
commit = SHA-256(s_i.pub || e_i.pub) = a466717dbbb423bdb1ea50d0ab2fbe84adf1d00ced9d63a3a8f5f9012e2b9cdf
macId  = hex(SHA-256(s_m.pub)[0..8]) = 19bd195f8fa9ecb9
```

### 9.2 ハンドシェイクのテキスト（この正確なバイト列、空白なし）

① hello（115 バイト）:

```
{"type":"hello","v":1,"mode":"pair","name":"iPhone 15 Pro","commit":"pGZxfbu0I72x6lDQqy++hK3x0AztnWOjqPX5AS4rnN8="}
```

② hello_ack（186 バイト）:

```
{"type":"hello_ack","v":1,"name":"MacBook Pro","os":"macos","id":"19bd195f8fa9ecb9","s":"ew1H2TQn+DERYHgcfHM/2J+IlwrvSQ2KoO4ZpMuKGxQ=","e":"/y7kVgHsG2cxDHeQQEWFrmlzMe7hwfjPJBlzHB//Pms="}
```

③ reveal（119 バイト。このテキストは `th` に入らない）:

```
{"type":"reveal","s":"e06Qm75//kTEZaIgA31gjuNYl9Me+XLwf3SJLLD3PxM=","e":"D6poTtKIZ7l/Smot7l34zpdOdrcBjj8iocTPJnhXDyA="}
```

### 9.3 導出値

```
ee    = d31a1338a14cf92083e61f66bf842151cf156318bcddc07e42443937c05dd640
es    = 1fdc192faa0212a9aae7bb4f41b580227fd5ad3e5d777faae230dfe973f3e805
se    = b21afd23cc289c5c693adc6d9c7198657e590320fa4dd7a0aaf606e441a2ea46
ikm   = ee || es || se   (96 バイト)
salt  = 52656d6f4465636b2f7631                      ("RemoDeck/v1")
th    = 6287f5a527e7c8d367d3b6e77e847d231f1f7f68c79fb99d55a3a58c5282366b   // SHA-256(hello || hello_ack || s_i.pub || e_i.pub)
k_i2r = 0aba982d3ce36a999ccea2da874d7993975ab92674ee075503b6c063e66d583a
k_r2i = 3073a125dc6638635f195017787968d444c8410103a0083defa23bb553e91900
sas_raw = b47b1d04  → uint32 = 3027967236 → mod 1000000 = 967236 → sas = "967236"
```

### 9.4 フレーム

④ iPhone → Mac、counter 0、鍵 `k_i2r`、平文 `{"type":"confirm"}`（18 バイト）→ フレーム 42 バイト:

```
nonce = 000000000000000000000000
frame = 0000000000000000                                   ← counter
        b2fe527664ca2d2e756f173e2a8cb7a6c588               ← ciphertext (18 B)
        9698fc3956fba0d6b5de7a73b63d47b6                   ← tag (16 B)
```

Mac → iPhone、counter 0、鍵 `k_r2i`、平文 `{"type":"pair_result","approved":true,"reason":null}`（52 バイト）→ フレーム 76 バイト:

```
nonce = 000000000000000000000000
frame = 0000000000000000                                   ← counter
        e4422b37ff8ace02b79aef790818e4ccf6b848922b6aabb7    ← ciphertext (52 B)
        1c468f8f1171214dd5d4e3e0212a0bf60001e396a5c113c9
        f69c6cb7
        3f7e5800082a045afd7cde28d0be589c                    ← tag (16 B)
```

### 9.5 異常系ベクタ（`negative_cases`）

各要素は `name`（識別名）、`description`（説明）、`expect`（拒否の理由）と、理由ごとの入力を持つ。実装は各入力を、示された段階で拒否しなければならない（Mac 側の検査ならいずれも何も送らずに切断、§4.3・§4.4・§5.2）。入力は §9 の正常系 `cases[0]` から作っている。

| `expect` | 入力フィールド | 拒否すべき処理 |
|---|---|---|
| `reject_base64` | `value`（不正な base64 文字列）、`field`、`reveal`（`value` を `s` に入れた `reveal` テキスト） | §3.2 の厳格なデコード（未使用ビットが0でない・パディングなし・URL-safe 文字・改行・31/33バイト） |
| `reject_non_canonical_key` | `public_key`（32バイトの base64） | §3.1 の正規形検査（`u ≥ p`、最上位ビットが1） |
| `reject_zero_shared_secret` | `responder_static_priv`・`responder_eph_priv`・`initiator_static_pub`・`initiator_eph_pub` | §4.3 手順3（Mac 側の DH 結果が全ゼロ。`initiator_eph_pub` は正規形の小位数点: 0、1、p−1、位数8の点2つ） |
| `reject_commit_mismatch` | `hello`・`reveal` のテキスト | §4.3 手順2（`SHA-256(s‖e)` が `hello.commit` と違う） |
| `reject_counter` | `key`（`k_i2r`）、`expected_counter`（0）、`frames`（先頭が対象） | §5.2 の counter 検査（counter 1 のフレーム、counter を書き換えたフレーム） |
| `reject_tag` | 同上 | §5.2 の tag 検証（tag・暗号文の1ビット反転） |
| `reject_first_frame_not_confirm` | 同上。`frames[0]` は counter 0 の正しい `ping`、`frames[1]` は counter 1 の `confirm` | §4.4（最初のフレームが復号できても `confirm` でなければ切断。`confirm` は counter 0 でなければならない） |

---

## 10. 安全性の考え方（要約）

- **許可なく操作できない**: 制御メッセージは `k_i2r` で暗号化されていなければ受理されない。`k_i2r` の導出には `se`（`s_i` の秘密鍵が必要）と `ee`/`es`（`e_i` の秘密鍵が必要）が入るので、Mac が許可済みとして保存した `s_i` の秘密鍵を持つ端末だけが有効なフレームを作れる。
- **鍵確認前は何も起きない**: Mac は `confirm` を復号できるまで、表示・許可ダイアログ・操作枠のどれにも触れない（ペアリング予算の消費だけは `hello_ack` 時点で行う）。許可済み iPhone の公開鍵（平文で見える）を名乗るだけの第三者は `confirm` を作れないので、「接続中」と表示させたり枠を占有したりできない。
- **通信内容を読めない**: 鍵は `ee` を含むので、通信を見ているだけの第三者には導出できない。
- **中間者**: 初回は SAS を両画面で照合する。中間者が介在すると両側の `th`・`ikm` が異なる。コミットメントにより各ハンドシェイク内で鍵を選び直すことはできず、Mac 側で何度もハンドシェイクを開く総当たりは、`hello_ack` 時点で消費されるペアリング予算（60秒に10件・同時1件、§4.6）で抑えられる。`resume` のハンドシェイクは `mode` が `th` に入っているため予算外でも総当たりに使えない。2回目以降は双方が保存した長期公開鍵で `es`/`se` が決まり、iPhone は `hello_ack.s` をピン留め照合する。
- **前方秘匿性**: 使い捨て鍵 `e_i`/`e_m` は接続後に破棄する。後で長期秘密鍵が漏れても、過去の接続の `ee` は再計算できない。
- **再送**: 同じ `hello`/`reveal` を再送しても Mac は毎回新しい `e_m` を作るので鍵が変わり、録画した `confirm` やフレームは復号できない。接続内の再送・並べ替え・欠落は counter（ちょうど +1）で拒否する。
- **方向の分離**: 送受信で別の鍵を使うので、反射（相手のフレームを送り返す）は復号に失敗する。

## 11. 既知の限界

- **識別子は秘匿しない**: `hello`/`hello_ack`/`reveal` は平文なので、同じネットワークの第三者には iPhone と Mac の表示名・長期公開鍵・`macId`・プロトコルバージョン・`mode`（初回ペアリングか再接続か）が見える。Bonjour の広告（名前・`macId`）も同様。
- **接続の事実は隠せない**: 第三者は「誰かがこの Mac に接続している」こと、通信の量・タイミング（操作の頻度など）は分かる。
- **妨害は防げない**: 同じ LAN の第三者は接続を切ったり、自分の鍵で `pair` 要求を送って許可ダイアログを出させたりできる。回数制限（鍵ごと: 60秒に3回拒否で60秒停止）は `s_i` を毎回変えれば回避できる。
- **ペアリング予算の枯渇（意図したトレードオフ）**: 第三者が `pair` の `hello` を送り続けると、ペアリング予算（60秒に10件・同時1件）を使い切り、その間は正規の iPhone の**新規ペアリング**も `busy_pairing` / `pairing_limited` で断られる。これは Mac 側での SAS の総当たりを防ぐための代償である。許可済み端末の再接続（`resume`）は予算の対象外なので影響を受けない。
- **未確認ハンドシェイクの枯渇**: 上限（全体8本・同一 IP 2本・5秒）を超えると最も古いものから追い出すので、第三者が遅い接続を並べても正規の iPhone は締め出されない。ただし第三者が多数の IP アドレスを使って非常に速い頻度で新しい接続を作り続ければ、正規のハンドシェイク（通常100ミリ秒以内）が完了前に追い出される可能性は残る。確認済みの接続（使用中の iPhone）は上限にも追い出しにも関係しない。
- **平文の失敗は偽造できる**: ハンドシェイク中の平文 `error` や `hello_ack` の鍵不一致は第三者が送れるので、iPhone の表示が一時的に誤った理由を示すことがある。そのため `resume` ではこれらで自動再接続を止めない（§7）。
- **ユーザーの照合に依存**: ユーザーが SAS を照合せずに「許可」すれば中間者や見知らぬ端末を許してしまう。
- **Bonjour の TXT は認証されない**: 偽の Mac を広告することはできるが、`resume` ではピン留めで、`pair` では SAS 照合で検出される。
- **クリップボードの上限**: 1メッセージ 65512 バイトを超える `clipboard_sync` は送られない。
- **同じ端末の置き換え**: 同じ `s_i` を持つ接続は、確認済み（`confirm` 復号済み）になった時点で同じ端末の古い ACTIVE 接続を `busy` なしで置き換える（§4.7）。これは `s_i` の秘密鍵を持つ者にしかできないので、第三者が使用中の端末を追い出す手段にはならない。
- **長期秘密鍵の漏えい**: 端末の長期秘密鍵が漏れた場合、その端末になりすました新しい接続ができる（過去の通信は読めない）。Mac 側で許可を取り消すことで止める。

---

## レビュー記録

- **2026-11-28 独立レビュー**（別の AI レビュー担当に本書のみを渡し、許可なき操作・盗聴・SAS をすり抜ける中間者・過去の通信の復号の可否と、暗号の組み立ての誤りを問うた）: 致命的指摘1件（C1: Mac 側での SAS の総当たり — `pair` ハンドシェイクを何度も開き、一致しない Mac 側 SAS を `confirm` 前に黙って捨てられる）と軽微な指摘4件（平文 `error` が認証されない／同時接続数の上限がない／非正規形の X25519 公開鍵を受け付ける／SAS の `mod 10^6` の偏りの記載がない）。すべて本版で修正した（§4.2 ペアリング予算、§4.6、§7 平文の失敗、§2 接続上限、§3.1 公開鍵の正規形）。
- **2026-11-28 再レビュー**: C1 と軽微4件は解消済みと確認。新たな重要指摘1件（N1: 同時接続8本の上限を、`resume` の遅い未確認接続で埋めると予算を使わずに許可済み iPhone を締め出せる）。本版で修正した: 上限は未確認ハンドシェイクだけに適用し、満杯時は最も古いものを追い出し、同一 IP は2本まで、TCP 受理から `confirm` まで合計5秒（§2、§4.9、§11）。あわせて平文のペアリング予算エラーを `pairing_limited` に改名し（`pair_result.reason:"rate_limited"` と区別）、Mac の鍵が変わったときに UI で新しい鍵を受け入れさせないことを §4.3 に明記した。
- **2026-11-28 ブランチ全体の最終レビュー（計画A）**: 重要2件・軽微9件を本版で修正した: 同じ iPhone の古い接続が自分の再接続を `busy` で締め出す問題（I1。§4.7・§4.8 の同一 `TrustedDevice.id` の黙った置き換え、§2 の Mac 側 TCP キープアライブ）、未記載だった `mac_permission_missing` を §6.1・§7 に「暗号化・切断しない・最終でない・変化ごとに1回」として記載し `mac_permission_ok` を追加（I2）、`name` の長さを UTF-16 コード単位に統一・表示名の無害化（§4.1）、1文字キー名の意味（§6.3）、`connected` 前のアプリ層 `ping` の禁止（§6.2・§8.2）、異常系テストベクタ `negative_cases` と正常系の `mac_id`・`reveal`（§9.5）。
- それ以前に作成者が自ら見つけて修正済みの問題: iPhone 側での SAS の総当たり（コミットメントの導入）、`th` に `reveal` のテキストを入れると総当たりが復活する問題（生鍵を入れる形に変更）、鍵確認前に操作枠を占有できる問題（`confirm` の導入）、counter の検査が緩い問題（ちょうど +1 に変更）。
