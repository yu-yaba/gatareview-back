# frozen_string_literal: true

require 'rails_helper'

# config/application.rb で使う機能だけを読み込んでいることの確認。rails/all に戻すと、
# Action Cable や Active Storage のルートがここに現れる。
RSpec.describe '公開しているルート' do
  it 'API とトップページのほかに、Rails の機能が追加したルートがないこと' do
    paths = Rails.application.routes.routes.map { |route| route.path.spec.to_s }

    expect(paths.grep_v(%r{\A/api/v1/})).to contain_exactly('/', '/*path(.:format)')
  end
end
