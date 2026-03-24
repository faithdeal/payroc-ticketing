require "rails_helper"

RSpec.describe "GET /api/v1/events", type: :request do
  let!(:published_event) { create(:event, :with_ticket_types, status: "published", starts_at: 5.days.from_now, ends_at: 5.days.from_now + 3.hours) }
  let!(:draft_event)     { create(:event, :draft) }
  let!(:past_event)      { create(:event, :past,   status: "published") }

  describe "GET /api/v1/events" do
    it "returns 200" do
      get "/api/v1/events"
      expect(response).to have_http_status(:ok)
    end

    it "returns only published upcoming events" do
      get "/api/v1/events"
      ids = json_response["data"].map { |e| e["id"] }
      expect(ids).to include(published_event.id)
      expect(ids).not_to include(draft_event.id)
      expect(ids).not_to include(past_event.id)
    end

    it "includes ticket_types for each event" do
      get "/api/v1/events"
      event_data = json_response["data"].find { |e| e["id"] == published_event.id }
      expect(event_data["ticket_types"]).to be_an(Array)
      expect(event_data["ticket_types"].length).to be >= 1
    end

    it "includes pagination meta" do
      get "/api/v1/events"
      expect(json_response["meta"]).to include("page", "per_page")
    end

    it "respects per_page param" do
      create_list(:event, 5, status: "published", starts_at: 10.days.from_now, ends_at: 10.days.from_now + 2.hours)
      get "/api/v1/events?per_page=2"
      expect(json_response["data"].length).to eq(2)
    end

    context "with available_only=true" do
      it "excludes sold-out events" do
        sold_out_event = create(:event, status: "published", starts_at: 3.days.from_now, ends_at: 3.days.from_now + 2.hours)
        create(:ticket_type, :sold_out, event: sold_out_event)

        get "/api/v1/events?available_only=true"
        ids = json_response["data"].map { |e| e["id"] }
        expect(ids).not_to include(sold_out_event.id)
      end
    end
  end

  describe "GET /api/v1/events/:id" do
    it "returns 200 with event data" do
      get "/api/v1/events/#{published_event.id}"
      expect(response).to have_http_status(:ok)
      expect(json_response["data"]["id"]).to eq(published_event.id)
    end

    it "includes ticket_types" do
      get "/api/v1/events/#{published_event.id}"
      expect(json_response["data"]["ticket_types"]).to be_an(Array)
    end

    it "returns 404 for unknown event" do
      get "/api/v1/events/999999"
      expect(response).to have_http_status(:not_found)
    end
  end
end

RSpec.describe "GET /api/v1/events/:event_id/ticket_types", type: :request do
  let!(:event)        { create(:event, status: "published", starts_at: 5.days.from_now, ends_at: 5.days.from_now + 3.hours) }
  let!(:active_tt)    { create(:ticket_type, event: event, active: true) }
  let!(:inactive_tt)  { create(:ticket_type, :inactive, event: event) }

  it "returns 200" do
    get "/api/v1/events/#{event.id}/ticket_types"
    expect(response).to have_http_status(:ok)
  end

  it "returns only active ticket types" do
    get "/api/v1/events/#{event.id}/ticket_types"
    ids = json_response["data"].map { |t| t["id"] }
    expect(ids).to include(active_tt.id)
    expect(ids).not_to include(inactive_tt.id)
  end

  it "includes available_count and sold_out fields" do
    get "/api/v1/events/#{event.id}/ticket_types"
    tt_data = json_response["data"].first
    expect(tt_data).to include("available_count", "sold_out", "price", "price_cents")
  end

  it "returns 404 for unknown event" do
    get "/api/v1/events/999999/ticket_types"
    expect(response).to have_http_status(:not_found)
  end
end
