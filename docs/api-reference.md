# バックエンド設計書: API リファレンス

## 共通
- Base path: `/api/v1`
- JSON API として利用する。
- 認証必須 API は `Authorization: Bearer <JWT>` を要求する。
- validation error は主に `422 Unprocessable Entity` を返す。`errors` は画面にそのまま出せる日本語の文言の配列（例: `コメントは30文字以上で入力してください`）。文言は `config/locales/ja.yml` で管理し、フロントは文言の一致で分岐しない。
- 権限不足は `403 Forbidden`、未認証は `401 Unauthorized` を返す。
- 存在しない id は `404` で `{ "error": "レビューが見つかりません" }` のように、リクエストの形が不正なとき（必要なキーがない・JSON が壊れている）は `400` で `{ "error": "リクエストの形式が正しくありません" }` を返す。

## 認証

### `POST /auth/google`
- 認証: 不要
- 目的: Google `id_token` を検証し、バックエンド JWT を発行する。
- 主な body:
  - `token`: 空でない文字列のGoogle `id_token`。最大16,384バイト
  - `remember`: remember me 指定
- 主な response:
  - `message`
  - `token`
  - `user`: `id`, `email`, `name`, `avatar_url`, `admin`

- `token` の型・空白・バイト数が不正な場合、外部照合やユーザー保存を行わず `401` を返す。

### `GET /auth/me`
- 認証: 任意。ただし `current_user` がない場合は `401`
- 目的: 現在ユーザーを返す。
- 主な response:
  - `user`: `id`, `email`, `name`, `avatar_url`, `reviews_count`, `admin`

### `POST /auth/logout`
- 認証: 必須
- 目的: ユーザーの `token_version` を更新して発行済みJWTを失効させ、ログアウト成功メッセージを返す。フロントは失効処理が成功してからセッションを破棄する。

## 講義

### `GET /lectures`
- 認証: 不要
- 目的: 講義一覧を検索、絞り込み、並び替え、ページングして返す。
- Query:
  - `page`: 1 始まり。未指定時 1
  - `search`: 講義名または教員名の LIKE 検索
  - `faculty`: 学部完全一致
  - `sort`: `newest`, `highestRating`, `mostReviewed`
  - `period_year`, `period_term`, `textbook`, `attendance`, `grading_type`, `content_difficulty`, `content_quality`
- Response:
  - `lectures`: 講義配列。各要素は `id`, `title`, `lecturer`, `faculty`, `avg_rating`, `review_count` のみ（`popular`・`no_reviews` も同じ）。
    - 講義の `created_at` / `updated_at` は返さない（講義はレビューと一緒に追加されることがあり、時刻からレビューの投稿時刻が推測できるため）。項目を増やすときは `Lecture::PUBLIC_ATTRIBUTES` を明示的に変更する。
  - `pagination`: `current_page`, `total_pages`, `total_count`, `per_page`

### `GET /lectures/:id`
- 認証: 不要
- 目的: 講義詳細を返す。
- Response:
  - 講義基本項目（`id`, `title`, `lecturer`, `faculty`。`created_at` / `updated_at` は返さない）
  - `avg_rating`
  - `review_count`

### `POST /lectures`
- 認証: 管理者必須
- 目的: 講義を作成する。
- Body:
  - `lecture.title`
  - `lecture.lecturer`
  - `lecture.faculty`
- 入力エラーは `422` で `{ "errors": ["授業名を入力してください", ...] }`（各項目255文字まで）。

### `GET /lectures/popular`
- 認証: 不要
- 目的: レビュー数が多い講義を最大 4 件返す。

### `GET /lectures/no_reviews`
- 認証: 不要
- 目的: レビューがない講義を最大 4 件ランダムな offset で返す。

### `GET /lectures/sitemap`
- 認証: 不要
- 目的: フロントの `sitemap.xml` 用に、レビューが 1 件以上ある講義の ID を 1 回で返す（一覧 API をページ送りしない）。
- Response:
  - `lecture_ids`: 講義 ID の配列（昇順）。
- 注意:
  - `Cache-Control: max-age=3600, public` を返す（公開情報のみのため）。
  - 最終更新日など、レビュー・講義の作成・更新時刻から作る値は返さない（日・月単位に丸めた値も含む）。匿名レビューは編集できないため、時刻からログイン投稿かどうかや同じ人の投稿が推測できてしまう。

## レビュー

### `GET /lectures/:lecture_id/reviews`
- 認証: 任意
- 目的: 講義に紐づくレビュー一覧と閲覧権限状態を返す。
- Response:
  - `reviews`: レビュー配列。各要素は `id`, `rating`, `content`, `lecture_id`, `textbook`, `attendance`, `grading_type`, `content_difficulty`, `content_quality`, `period_year`, `period_term`, `thanks_count`, `is_own` と、ログイン中だけの `thanked` のみ。古い順（同じ投稿時刻なら id の小さい順）に並べて返す。
    - `is_own`: Bearer トークンのユーザーが投稿者本人なら `true`。未ログイン、無効なトークン、匿名投稿、他人の投稿は `false`。
    - `thanked`: Bearer トークンのユーザーがありがとうを送っていれば `true`。未ログインと無効なトークンでは項目自体を返さない。
  - `access`: `restriction_enabled`, `access_granted`
- 注意:
  - レビュー閲覧制限が有効で権限がない場合、先頭レビュー以外の本文は先頭 30 文字のみ返る。
  - 投稿者を特定・名寄せできる値（`user`, `user_id`, Google の表示名・プロフィール画像 URL）は返さない。`created_at` / `updated_at` も返さない（匿名レビューは編集できないため、編集時刻からログイン投稿かどうかや同じ人の投稿が推測できてしまう）。画面に投稿者を表示しておらず、利用者は匿名で投稿している前提のため。項目を増やすときは `ReviewsController::PUBLIC_REVIEW_ATTRIBUTES` を明示的に変更する。

### `POST /lectures/:lecture_id/reviews`
- 認証: 任意
- 目的: レビューを作成する。ログイン済みならユーザーに紐付け、未ログインなら匿名投稿にする。
- Body:
  - `token`: reCAPTCHA token
  - `review.rating`
  - `review.content`
  - `review.period_year`
  - `review.period_term`
  - `review.textbook`
  - `review.attendance`
  - `review.grading_type`
  - `review.content_difficulty`
  - `review.content_quality`
- Response: `201` で `{ "success": true, "review": { ... } }`。`review` は `GET /lectures/:lecture_id/reviews` の各要素と同じ項目（`thanked` を除く。ログイン投稿なら `is_own: true`、匿名投稿なら `false`）。
- 再送: ログインユーザーが同じ講義に、`review` の全項目が同じレビューを10分以内に投稿済みなら、通信のやり直しとみなして新しく作らず、本人のそのレビューを `200` で同じ形で返す。項目が1つでも違えば別の投稿として扱う（2件目なので `422`）。
  - 匿名投稿は再送としてまとめない。匿名どうしをまとめると、公開中のレビュー本文を匿名で送り直すだけで、そのレビューが匿名投稿かログイン投稿かを見分けられてしまうため。
- 注意:
  - production では `RECAPTCHA_SECRET_KEY` が必須。
  - ログインユーザーは同一講義に複数レビューを投稿できない。2件目は `422` で `errors: ["この授業にはすでにレビューを投稿しています"]`。同時に届いた投稿も DB の一意インデックスで止め、同じ応答にする。

### `PATCH /reviews/:id`
- 認証: 必須
- 目的: 自分のレビューを更新する。
- Body: 作成時と同じ `review` 項目。
- Response: `{ "success": true, "review": { ... } }`。`review` は一覧の各要素と同じ項目（`thanked` を除く）で `is_own: true`。
- 権限: 投稿者本人のみ。
- 一意インデックス追加前にできた重複レビューも、本人はそれぞれ編集できる（重複の確認は投稿者・講義が変わるときだけ行う）。

### `DELETE /reviews/:id`
- 認証: 必須
- 目的: 自分のレビューを削除する。
- 権限: 投稿者本人のみ。

### `GET /reviews/total`
- 認証: 不要
- 目的: 全レビュー数を返す。
- Response: `{ "count": number }`

### `GET /reviews/latest`
- 認証: 不要（トークンを送っても応答は変わらない）
- 目的: 最新レビューを最大 4 件返す。
- Response:
  - 配列（新しい順。同じ投稿時刻なら id の大きい順）。各要素は `id`, `rating`, `content`, `lecture`（`id`, `title`, `lecturer`, `faculty`）のみ。投稿者情報（`user`, `user_id`）と投稿時刻は返さない。

## ブックマーク

### `POST /lectures/:lecture_id/bookmarks`
- 認証: 必須
- 目的: 現在ユーザーの講義ブックマークを作成する。
- 登録済みなら（連打で同時に届いた場合も）`422` で `errors: ["この授業はすでにブックマークしています"]`。

### `GET /lectures/:lecture_id/bookmarks`
- 認証: 必須
- 目的: 現在ユーザーが対象講義をブックマーク済みか返す。
- Response: `{ "bookmarked": true | false }`

### `DELETE /lectures/:lecture_id/bookmarks`
- 認証: 必須
- 目的: 現在ユーザーの対象講義ブックマークを削除する。

## ありがとう

### `POST /reviews/:review_id/thanks`
- 認証: 必須
- 目的: 現在ユーザーが対象レビューにありがとうを送る。
- Response: `thanks_count` を含む。
- 送信済みなら（連打で同時に届いた場合も）`422` で `errors: ["このレビューにはすでにありがとうを送っています"]`。自分のレビューには `422` で `errors: ["自分のレビューにはありがとうできません"]`。

### `GET /reviews/:review_id/thanks`
- 認証: 必須
- 目的: 現在ユーザーが対象レビューにありがとう済みか返す。
- Response: `thanked`, `thanks_count`

### `DELETE /reviews/:review_id/thanks`
- 認証: 必須
- 目的: 現在ユーザーのありがとうを取り消す。
- Response: `thanks_count` を含む。

## 管理設定

### `GET /admin/review-access`
- 認証: 管理者必須
- 目的: レビュー閲覧制限設定を返す。
- Response:
  - `lecture_review_restriction_enabled`
  - `updated_at`
  - `last_updated_by`

### `PATCH /admin/review-access`
- 認証: 管理者必須
- 目的: レビュー閲覧制限設定を更新する。
- Body:
  - `review_access.lecture_review_restriction_enabled`: `true` または `false`

## マイページ

### `GET /mypage`
- 認証: 必須
- 目的: 現在ユーザーのマイページ概要を返す。
- Response:
  - `user`
  - `statistics`
  - `bookmarked_lectures`
  - `user_reviews`
  - `ranking_position`: `position` は、自分の現在の投稿数と、ほかの利用者の前月末（日本時間）までの投稿数を比べた順位。`user_reviews_count` は自分の現在の投稿数。

### `GET /mypage/reviews`
- 認証: 必須
- 目的: 現在ユーザーのレビュー一覧をページングして返す。
- Query:
  - `page`: 未指定時 1
  - `per_page`: 未指定時 10、最大 50
- Response:
  - `reviews`
  - `pagination`
  - `statistics`

### `GET /mypage/bookmarks`
- 認証: 必須
- 目的: 現在ユーザーのブックマーク講義一覧をページングして返す。
- Query:
  - `page`: 未指定時 1
  - `per_page`: 未指定時 10、最大 50
- Response:
  - `bookmarks`
  - `pagination`
  - `statistics`
