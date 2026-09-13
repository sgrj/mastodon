# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'UnloggedBrowsing', :js, :streaming, academy: :disabled,
                                                    reason: 'the fork redirects anonymous visitors from / to /auth/sign_up rather than serving the web app, so nothing renders for a logged-out browser (HomeController#index)' do
  subject { page }

  before do
    visit root_path
  end

  it 'loads the home page' do
    expect(subject).to have_css('div.app-holder')

    expect(subject).to have_css('nav')
    expect(subject).to have_css('main')
    expect(subject).to have_css('h1', text: frontend_translations('tabs_bar.explore'))
  end
end
