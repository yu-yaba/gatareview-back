# frozen_string_literal: true

class Lecture < ApplicationRecord
  # Keep already-added, unused feature columns out of the existing API.
  self.ignored_columns += %w[normalized_key merged_into_lecture_id merged_at]

  # 公開APIで返す授業の項目。created_at / updated_at は返さない。
  # 授業はレビューと一緒に追加されることがあり、作成・更新時刻からレビューの投稿時刻が推測できるため
  # （レビューの時刻を公開APIから外したのと同じ理由）。項目を増やすときはここを明示的に変える。
  PUBLIC_ATTRIBUTES = %i[id title lecturer faculty].freeze

  has_many :reviews
  has_many :bookmarks, dependent: :destroy
  
  before_validation :strip_attributes
  
  validates :title, :lecturer, :faculty, presence: true
  validates :title, :lecturer, :faculty, length: { maximum: 255 }
  validates :title, uniqueness: { scope: %i[lecturer faculty] }

  # 検索用スコープ。title / lecturer は照合順序 ci_ai（db/migrate/20261123000000_*）なので、
  # LIKE でも大文字小文字・全角半角・ひらがなカタカナ・濁点の有無を区別せずに部分一致で探す。
  # 空白だけの検索語は条件なしとして扱う。
  scope :search_by_title_and_lecturer, lambda { |query|
    keyword = normalize_search_keyword(query)
    if keyword.present?
      sanitized_query = "%#{sanitize_sql_like(keyword)}%"
      where('lectures.title LIKE :query OR lectures.lecturer LIKE :query', query: sanitized_query)
    end
  }

  # 照合順序 ci_ai が比べるときに無視する文字。文字・数字・記号・空白以外（結合文字、ゼロ幅スペースなどの
  # 見えない文字）と、半角の濁点・半濁点、アラビア文字などの一部。
  # 除き漏れがないことは spec/models/postgresql_behavior_spec.rb で DB と照らし合わせている。
  # 外字と、絵文字・漢字の領域は、この Ruby がまだ知らない新しい文字でも残す。除くと検索語が空になり、全件が出る。
  CHARACTERS_IGNORED_BY_COLLATION = Regexp.union(
    /[^\p{L}\p{N}\p{P}\p{S}\p{Co}\u{1F000}-\u{1FBFF}\u{20000}-\u{3FFFD}[:space:]]/,
    /[\uFF9E\uFF9F\u0640\u07FA\u0824\u0828\u180A\u1CD3\u1CF2\u1CF3\uFC5E-\uFC63\uFCF2-\uFCF4\uFE70-\uFE7F]/
  )

  # 前後の空白（全角スペース・タブ・改行を含む）と、残しても検索結果が変わらない文字を除く。
  # 途中の空白はそのまま残す。既存データには「伊藤  守」のように空白が2つ続く担当教員名があり、
  # まとめるとその名前をそのまま貼り付けた検索で見つからなくなるため。
  # なお照合順序 ci_ai では全角・半角スペースは同じ文字として比較される。
  def self.normalize_search_keyword(query)
    query.to_s.gsub(CHARACTERS_IGNORED_BY_COLLATION, '').gsub(/\A[[:space:]]+|[[:space:]]+\z/, '')
  end

  def self.as_json_reviews(lectures)
    records = lectures.select(*PUBLIC_ATTRIBUTES).to_a
    return [] if records.empty?

    statistics = Review.where(lecture_id: records.map(&:id))
                       .group(:lecture_id)
                       .pluck(:lecture_id, Arel.sql('AVG(rating)'), Arel.sql('COUNT(*)'))
                       .to_h { |id, average, count| [id, [average, count]] }

    records.map do |lecture|
      average, count = statistics.fetch(lecture.id, [0, 0])
      {
        id: lecture.id,
        title: lecture.title,
        lecturer: lecture.lecturer,
        faculty: lecture.faculty,
        avg_rating: (average || 0).round(1),
        review_count: count
      }
    end
  end

  def as_json_with_reviews
    avg_rating, review_count = reviews.pick(Arel.sql('AVG(rating)'), Arel.sql('COUNT(*)'))

    # 公開する基本属性だけを取得し、追加情報をマージ
    as_json(only: PUBLIC_ATTRIBUTES).merge(
      avg_rating: (avg_rating || 0).round(1),
      review_count: review_count
    )
  end

  private

  def strip_attributes
    self.title = title&.strip
    self.lecturer = lecturer&.strip
    self.faculty = faculty&.strip
  end
end
