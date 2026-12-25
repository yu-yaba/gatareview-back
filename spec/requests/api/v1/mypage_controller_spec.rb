# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Api::V1::MypageController, type: :request do
  let(:user) { create(:user) }
  let(:headers) { { 'Authorization' => "Bearer #{JsonWebToken.encode(user.jwt_payload)}" } }

  describe 'GET /api/v1/mypage の順位' do
    include ActiveSupport::Testing::TimeHelpers

    def ranking
      get '/api/v1/mypage', headers: headers
      response.parsed_body.fetch('ranking_position')
    end

    it 'ほかの利用者の投稿は、翌月（日本時間）になってから順位に反映すること' do
      april_first = Time.utc(2026, 3, 31, 15, 0)
      create(:review, user: create(:user), created_at: april_first)

      travel_to(Time.utc(2026, 4, 30, 14, 59)) do
        expect(ranking).to eq('position' => 1, 'user_reviews_count' => 0)
      end

      travel_to(Time.utc(2026, 4, 30, 15, 0)) do
        expect(ranking).to eq('position' => 2, 'user_reviews_count' => 0)
      end
    end

    it '自分の投稿はすぐに順位へ反映すること' do
      create(:review, user: create(:user), created_at: 2.months.ago)
      expect(ranking).to eq('position' => 2, 'user_reviews_count' => 0)

      create(:review, user: user)
      expect(ranking).to eq('position' => 1, 'user_reviews_count' => 1)
    end
  end

  describe 'GET /api/v1/mypage/bookmarks' do
    context 'ブックマーク日時が同じ授業が多数ある場合' do
      let!(:lectures) { create_list(:lecture, 35) }

      before do
        lectures.each { |lecture| Bookmark.create!(user: user, lecture: lecture) }
        bookmarked_at = Time.zone.parse('2026-04-01 09:00:00')
        Bookmark.update_all(created_at: bookmarked_at, updated_at: bookmarked_at)
      end

      it '全ページを辿ると重複も欠けもなく、新しいブックマーク順に並ぶこと' do
        ids = (1..4).flat_map do |page|
          get '/api/v1/mypage/bookmarks', params: { page: page, per_page: 10 }, headers: headers
          expect(response).to have_http_status(:ok)
          response.parsed_body.fetch('bookmarks').pluck('id')
        end

        expect(ids.tally.select { |_id, count| count > 1 }.keys).to eq([]), '複数ページに重複して表示される授業がある'
        expect(ids).to eq(lectures.map(&:id).reverse)
      end
    end
  end
end
