# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::NotesController, type: :controller do
  render_views

  let(:admin) { create(:user, :as_admin, twitter: "@getpublify") }
  let(:publisher) { create(:user, :as_publisher, twitter: "@publisher") }
  let!(:blog) { create(:blog, limit_article_display: 10) }

  describe "#index" do
    let!(:notes) { create_list(:note, 2) }

    before do
      sign_in admin
    end

    it "shows the index template" do
      get :index
      expect(response).to render_template("index")
    end

    it "lists existing notes" do
      get :index
      expect(assigns(:notes)).to match_array notes
    end

    it "assigns a new note for the note form" do
      get :index

      aggregate_failures do
        expect(assigns(:note)).to be_a(Note)
        expect(assigns(:note).author).to eq(admin.login)
        expect(assigns(:note).user).to eq(admin)
      end
    end

    it "lists notes without publication date" do
      create(:note, published_at: nil)

      get :index
      expect(response).to be_successful
    end
  end

  describe "#create" do
    before do
      sign_in admin
    end

    context "a simple note" do
      before { post :create, params: { note: { body: "Emphasis _mine_" } } }

      it { expect(response).to redirect_to(admin_notes_path) }
      it { expect(flash[:notice]).to eq(I18n.t("notice.note_successfully_created")) }
    end

    it "creates a note" do
      expect do
        post :create, params: { note: { body: "Emphasis _mine_" } }
      end.to change(Note, :count).from(0).to(1)
    end

    context "with twitter access configured" do
      before do
        blog.twitter_consumer_key = "consumer_key"
        blog.twitter_consumer_secret = "consumer_secret"
        blog.save

        admin.twitter_oauth_token = "oauth_token"
        admin.twitter_oauth_token_secret = "oauth_token"
        admin.save
      end

      it "sends the note to twitter" do
        expect(Note.count).to eq(0)
        twitter_cli = double(:twitter_cli)
        expect(Twitter::Client).to receive(:new).and_return(twitter_cli)
        tweet = Struct.new(:attrs).new({ id_str: "2344" })
        expect(twitter_cli).to receive(:update).and_return(tweet)
        post :create, params: { note: { body: "Emphasis _mine_, arguments *strong*" },
                                push_to_twitter: "true" }
        expect(Note.first.twitter_id).to eq("2344")
      end
    end
  end

  describe "#edit" do
    context "when accessing as admin" do
      let!(:note) { create(:note, user: admin) }
      let!(:other_note) { create(:note, user: publisher) }

      before do
        sign_in admin
      end

      it "successfully renders edit for own note" do
        get :edit, params: { id: note.id }
        aggregate_failures do
          expect(response).to render_template("edit")
          expect(response).to be_successful
          expect(assigns(:note)).to eq(note)
        end
      end

      it "successfully renders edit for other's note" do
        get :edit, params: { id: other_note.id }
        aggregate_failures do
          expect(response).to render_template("edit")
          expect(response).to be_successful
          expect(assigns(:note)).to eq(other_note)
        end
      end

      it "assigns notes to show a list" do
        get :edit, params: { id: note.id }
        expect(assigns(:notes)).to contain_exactly(note, other_note)
      end
    end

    context "when accessing as publisher" do
      let!(:note) { create(:note, user: publisher) }
      let!(:other_note) { create(:note, user: admin) }

      before do
        sign_in publisher
      end

      it "successfully renders edit for own note" do
        get :edit, params: { id: note.id }
        aggregate_failures do
          expect(response).to render_template("edit")
          expect(response).to be_successful
          expect(assigns(:note)).to eq(note)
        end
      end

      it "refuses to renders edit for other's note" do
        get :edit, params: { id: other_note.id }
        expect(response).to redirect_to admin_notes_url
      end

      it "assigns notes to show a list" do
        get :edit, params: { id: note.id }
        expect(assigns(:notes)).to contain_exactly(note, other_note)
      end
    end
  end

  describe "#update" do
    context "when accessing as admin" do
      let(:note) { create(:note, user: admin) }
      let(:other_note) { create(:note, user: publisher) }

      before do
        sign_in admin
      end

      it "updates own note" do
        post :update, params: { id: note.id, note: { body: "new body" } }
        expect(note.reload.body).to eq("new body")
      end

      it "updates other's note" do
        post :update, params: { id: other_note.id, note: { body: "new body" } }
        expect(other_note.reload.body).to eq("new body")
      end

      it "redirects to the index" do
        post :update, params: { id: note.id, note: { body: "new body" } }
        expect(response).to redirect_to admin_notes_url
      end
    end

    context "when accessing as publisher" do
      let(:note) { create(:note, user: publisher) }
      let(:other_note) { create(:note, user: admin) }

      before do
        sign_in publisher
      end

      it "updates own note" do
        post :update, params: { id: note.id, note: { body: "new body" } }
        expect(note.reload.body).to eq("new body")
      end

      it "does not update other's note" do
        post :update, params: { id: other_note.id, note: { body: "new body" } }
        expect(other_note.reload.body).not_to eq("new body")
      end

      it "redirects to the index" do
        post :update, params: { id: note.id, note: { body: "new body" } }
        expect(response).to redirect_to admin_notes_url
      end
    end
  end

  describe "#show" do
    context "when accessing as admin" do
      let(:note) { create(:note, user: admin) }
      let(:other_note) { create(:note, user: publisher) }

      before do
        sign_in admin
      end

      it "shows own note" do
        get :show, params: { id: note.id }
        expect(response).to render_template("show")
      end

      it "shows other's note" do
        get :show, params: { id: other_note.id }
        expect(response).to render_template("show")
      end
    end

    context "when accessing as publisher" do
      let(:note) { create(:note, user: publisher) }
      let(:other_note) { create(:note, user: admin) }

      before do
        sign_in publisher
      end

      it "shows own note" do
        get :show, params: { id: note.id }
        expect(response).to render_template("show")
      end

      it "does not show other's note" do
        get :show, params: { id: other_note.id }
        expect(response).to redirect_to admin_notes_url
      end
    end
  end

  describe "#destroy" do
    context "when accessing as admin" do
      let!(:note) { create(:note, user: admin) }
      let!(:other_note) { create(:note, user: publisher) }

      before do
        sign_in admin
      end

      it "destroys own note" do
        expect do
          post :destroy, params: { id: note.id }
        end.to change(Note, :count).by(-1)
      end

      it "destroys other's note" do
        expect do
          post :destroy, params: { id: other_note.id }
        end.to change(Note, :count).by(-1)
      end

      it "redirects to the notes list" do
        post :destroy, params: { id: note.id }
        expect(response).to redirect_to(admin_notes_path)
      end
    end

    context "when accessing as publisher" do
      let!(:note) { create(:note, user: publisher) }
      let!(:other_note) { create(:note, user: admin) }

      before do
        sign_in publisher
      end

      it "destroys own note" do
        expect do
          post :destroy, params: { id: note.id }
        end.to change(Note, :count).by(-1)
      end

      it "does not destroy other's note" do
        expect do
          post :destroy, params: { id: other_note.id }
        end.not_to change(Note, :count)
      end

      it "redirects to the notes list" do
        post :destroy, params: { id: note.id }
        expect(response).to redirect_to(admin_notes_path)
      end
    end
  end
end
