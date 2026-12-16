# frozen_string_literal: true

require "spec_helper"

module Decidim::NavigationMaps
  describe SaveBlueprints do
    subject { described_class.new(forms) }

    let(:organization) { create(:organization) }
    let(:content_block) { create(:content_block, organization:, manifest_name: :navigation_map, scope_name: :homepage) }

    let(:forms) do
      instance_double(
        BlueprintForms,
        blueprints:,
        current_organization: organization,
        content_block_id: content_block.id
      )
    end
    let(:blueprints) { [form, other_form] }
    let(:form) do
      double(
        BlueprintForm,
        blueprint: blueprint_object,
        id:,
        title:,
        height:,
        description: title,
        remove:,
        image: uploaded_image
      )
    end
    let(:other_form) do
      double(
        BlueprintForm,
        blueprint: blueprint_object,
        id: 2,
        title:,
        height:,
        description: nil,
        remove: false,
        image: nil
      )
    end
    let(:blueprint_object) do
      {
        "1" => {
          type: "Feature",
          geometry: data
        }
      }
    end
    let(:data) do
      { x: 0.5, y: 0.6 }
    end
    let(:title) { Decidim::Faker::Localized.sentence(word_count: 2) }
    let(:height) { 500 }
    let(:id) { 1 }
    let(:remove) { false }
    let(:uploaded_image) do
      Rack::Test::UploadedFile.new(
        Decidim::Dev.test_file("city.jpeg", "image/jpeg"),
        "image/jpeg"
      )
    end

    before do
      allow(form).to receive(:invalid?).and_return(false)
      allow(other_form).to receive(:invalid?).and_return(false)
    end

    context "when everything is ok" do
      it "broadcasts ok" do
        expect { subject.call }.to broadcast(:ok)
      end

      it "creates all the blueprints" do
        expect { subject.call }.to change(Blueprint, :count).by(2)
      end

      it "creates all blueprints belonging to content block" do
        expect { subject.call }.to change(Blueprint.where(content_block:), :count).by(2)
      end
    end

    context "when one form is invalid" do
      before do
        allow(form).to receive(:invalid?).and_return(true)
      end

      it "still broadcasts ok" do
        expect { subject.call }.to broadcast(:ok)
      end

      it "creates one blueprint" do
        expect { subject.call }.to change(Blueprint, :count).by(1)
      end
    end

    context "when one form is removed" do
      let!(:blueprint) { create(:blueprint, organization:) }
      let(:remove) { true }
      let(:id) { blueprint.id }
      let(:blueprints) { [form] }

      it "still broadcasts ok" do
        expect { subject.call }.to broadcast(:ok)
      end

      it "creates one blueprint" do
        expect { subject.call }.to change(Blueprint, :count).by(-1)
      end
    end

    context "when the areas of an existing blueprint change" do
      let!(:blueprint) { create(:blueprint, organization:, content_block:) }
      let!(:area) { create(:blueprint_area, blueprint:, area_id: "1", area: { x: 0.1, y: 0.2 }) }
      let!(:removed_area) { create(:blueprint_area, blueprint:, area_id: "3") }
      let(:id) { blueprint.id }
      let(:blueprints) { [form] }
      let(:blueprint_object) do
        {
          "1" => { type: "Feature", geometry: data },
          "2" => { type: "Feature", geometry: { x: 0.7, y: 0.8 } }
        }
      end

      it "saves the new geometry of the existing area" do
        subject.call
        expect(area.reload.area).to eq("x" => 0.5, "y" => 0.6)
      end

      it "creates the new area and removes the missing one" do
        subject.call
        expect(blueprint.areas.reload.pluck(:area_id)).to contain_exactly("1", "2")
      end

      context "when saving an area fails" do
        let(:failing_area) { BlueprintArea.new(area_id: "2", blueprint:) }

        before do
          allow(BlueprintArea).to receive(:find_or_initialize_by).and_call_original
          allow(BlueprintArea).to receive(:find_or_initialize_by).with(area_id: "2", blueprint:).and_return(failing_area)
          allow(failing_area).to receive(:save!).and_raise(ActiveRecord::RecordInvalid.new(failing_area))
        end

        it "does not save anything" do
          expect { subject.call }.to raise_error(ActiveRecord::RecordInvalid)
          expect(area.reload.area).to eq("x" => 0.1, "y" => 0.2)
          expect(blueprint.reload.height).not_to eq(height)
          expect(blueprint.areas.reload.pluck(:area_id)).to contain_exactly("1", "3")
        end
      end
    end

    context "when saving an area of the second blueprint fails" do
      let!(:first_blueprint) { create(:blueprint, organization:, content_block:) }
      let!(:first_area) { create(:blueprint_area, blueprint: first_blueprint, area_id: "1", area: { x: 0.1, y: 0.2 }) }
      let!(:second_blueprint) { create(:blueprint, organization:, content_block:) }
      let(:failing_area) { BlueprintArea.new(area_id: "9", blueprint: second_blueprint) }
      let(:id) { first_blueprint.id }
      let(:other_form) do
        double(
          BlueprintForm,
          blueprint: { "9" => { type: "Feature", geometry: { x: 0.3, y: 0.4 } } },
          id: second_blueprint.id,
          title:,
          height:,
          description: nil,
          remove: false,
          image: nil
        )
      end

      before do
        allow(BlueprintArea).to receive(:find_or_initialize_by).and_call_original
        allow(BlueprintArea).to receive(:find_or_initialize_by).with(area_id: "9", blueprint: second_blueprint).and_return(failing_area)
        allow(failing_area).to receive(:save!).and_raise(ActiveRecord::RecordInvalid.new(failing_area))
      end

      it "rolls back the first blueprint too" do
        expect { subject.call }.to raise_error(ActiveRecord::RecordInvalid)
        expect(first_area.reload.area).to eq("x" => 0.1, "y" => 0.2)
        expect(first_blueprint.reload.height).not_to eq(height)
      end
    end

    context "when a new blueprint has areas" do
      let(:id) { nil }
      let(:blueprints) { [form] }

      it "creates the areas" do
        expect { subject.call }.to change(BlueprintArea, :count).by(1)
      end
    end

    context "when the blueprint belongs to another organization" do
      let!(:blueprint) { create(:blueprint) }
      let(:id) { blueprint.id }
      let(:blueprints) { [form] }

      it "does not update it" do
        expect { subject.call }.not_to(change { blueprint.reload.title })
      end

      context "and it is removed" do
        let(:remove) { true }

        it "does not destroy it" do
          expect { subject.call }.not_to change(Blueprint, :count)
        end
      end
    end
  end
end
