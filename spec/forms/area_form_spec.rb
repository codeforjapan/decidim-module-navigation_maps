# frozen_string_literal: true

require "spec_helper"

module Decidim::NavigationMaps
  describe AreaForm do
    subject { described_class.from_params(attributes).with_context(context) }

    let(:blueprint) { create(:blueprint) }
    let(:title) { Decidim::Faker::Localized.sentence(word_count: 2) }
    let(:description) { Decidim::Faker::Localized.paragraph }
    let(:area) do
      {
        "x" => "x data",
        "y" => "y data"
      }
    end
    let(:attributes) do
      {
        title:,
        description:,
        area:
      }
    end
    let(:context) do
      {
        "current_blueprint" => blueprint
      }
    end

    context "when everything is OK" do
      it { is_expected.to be_valid }
    end

    context "when the link is a web link, a path or an anchor" do
      %w(https://example.org/processes /processes #map1).each do |value|
        context "with #{value.inspect}" do
          let(:attributes) { { title:, description:, area:, link: value } }

          it { is_expected.to be_valid }
        end
      end
    end

    context "when the link uses another scheme" do
      ["javascript:alert(1)", " JavaScript:alert(1)", "data:text/html,x", "java\nscript:alert(1)"].each do |value|
        context "with #{value.inspect}" do
          let(:attributes) { { title:, description:, area:, link: value } }

          it { is_expected.to be_invalid }
        end
      end
    end
  end
end
