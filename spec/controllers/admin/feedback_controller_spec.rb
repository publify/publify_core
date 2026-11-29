# frozen_string_literal: true

require "rails_helper"

RSpec.describe Admin::FeedbackController, type: :controller do
  render_views

  let(:feedback_from_own_article) { create(:comment, article: article) }
  let(:feedback_from_not_own_article) { create(:spam_comment) }

  # NOTE: New specs must use describe "#<action_name>" at the top level!

  describe "#index" do
    context "when signed in as an admin" do
      let(:user) { create(:user, :as_admin) }
      let(:article) { create(:article) }
      let!(:ham) { create(:comment, article: article) }
      let!(:spam) { create(:spam_comment, article: article) }
      let!(:presumed_ham) { create(:presumed_ham_comment) }
      let!(:presumed_spam) { create(:presumed_spam_comment) }

      before do
        sign_in user
      end

      it "is successful" do
        get :index, params: {}
        expect(response).to be_successful
      end

      it "renders the index template" do
        get :index, params: {}
        expect(response).to render_template("index")
      end

      it "renders all feedback if no filtering is applied" do
        get :index, params: {}
        expect(assigns(:feedback).size).to eq(4)
      end

      it "applies the 'unapproved' filter" do
        get :index, params: { only: "unapproved" }
        expect(assigns(:feedback)).to contain_exactly(presumed_ham, presumed_spam)
      end

      it "applies the 'spam' filter" do
        get :index, params: { only: "spam" }
        expect(assigns(:feedback)).to eq([spam])
      end

      it "applies the 'presumed_spam' filter" do
        get :index, params: { only: "presumed_spam" }
        expect(assigns(:feedback)).to eq([presumed_spam])
      end

      it "applies the 'presumed_ham' filter" do
        get :index, params: { only: "presumed_ham" }
        expect(assigns(:feedback)).to contain_exactly(presumed_ham)
      end

      it "handles an empty page param" do
        get :index, params: { page: "" }
        expect(assigns(:feedback).size).to eq(4)
      end

      context "when scoped to an article" do
        it "sees all feedback on one article" do
          get :index, params: { article_id: article.id }
          aggregate_failures do
            expect(response).to be_successful
            expect(response).to render_template("index")
            expect(assigns(:article)).to eq(article)
            expect(assigns(:feedback)).to contain_exactly(ham, spam)
          end
        end

        it "includes hidden article id field in bulkops form" do
          get :index, params: { article_id: article.id }
          expect(response.body)
            .to have_css("form[action='/admin/feedback/bulkops'] input[name=article_id]",
                         visible: :hidden)
        end

        it "sees only spam feedback on one article" do
          get :index, params: { article_id: article.id, only: "spam" }
          aggregate_failures do
            expect(response).to be_successful
            expect(response).to render_template("index")
            expect(assigns(:article)).to eq(article)
            expect(assigns(:feedback)).to eq [spam]
          end
        end

        it "sees only ham feedback on one article" do
          get :index, params: { article_id: article.id, only: "ham" }
          aggregate_failures do
            expect(response).to be_successful
            expect(response).to render_template("index")
            expect(assigns(:article)).to eq(article)
            expect(assigns(:feedback)).to eq [ham]
          end
        end

        it "renders error if bad article id" do
          expect do
            get :index, params: { article_id: 102_302 }
          end.to raise_error(ActiveRecord::RecordNotFound)
        end
      end
    end
  end

  describe "#change_state" do
    let(:article) { create(:article, user: user) }

    before do
      create(:blog)
    end

    context "when signed in as an admin user" do
      let(:user) { create(:user, :as_admin) }

      before do
        sign_in user
      end

      it "allows changing state on feedback on their own article" do
        expect do
          post :change_state, xhr: true, params: { id: feedback_from_own_article.id }
          feedback_from_own_article.reload
        end.to change(feedback_from_own_article, :state).from("ham").to("spam")
      end

      it "allows changing state on feedback on another user's article" do
        expect do
          post :change_state, xhr: true, params: { id: feedback_from_not_own_article.id }
          feedback_from_not_own_article.reload
        end.to change(feedback_from_not_own_article, :state).from("spam").to("ham")
      end
    end

    context "when signed in as a publisher" do
      let(:user) { create(:user, :as_publisher) }

      before do
        sign_in user
      end

      it "allows changing state on feedback on their own article" do
        expect do
          post :change_state, xhr: true, params: { id: feedback_from_own_article.id }
          feedback_from_own_article.reload
        end.to change(feedback_from_own_article, :state).from("ham").to("spam")
      end

      it "does not allow changing state on feedback on another user's article" do
        expect do
          post :change_state, xhr: true, params: { id: feedback_from_not_own_article.id }
          feedback_from_not_own_article.reload
        end.not_to change(feedback_from_not_own_article, :state)
      end
    end
  end

  shared_examples_for "destroy feedback with feedback from own article" do
    it "destroys feedback" do
      id = feedback_from_own_article.id
      expect do
        delete "destroy", params: { id: id }
      end.to change(Feedback, :count)
      expect do
        Feedback.find(feedback_from_own_article.id)
      end.to raise_error(ActiveRecord::RecordNotFound)
    end

    it "redirects to feedback from article" do
      delete "destroy", params: { id: feedback_from_own_article.id }
      expect(response).to redirect_to admin_article_feedback_index_path(article)
    end
  end

  describe "logged in admin user" do
    let(:admin) { create(:user, :as_admin) }
    let(:article) { create(:article, user: admin) }

    before do
      create(:blog)
      sign_in admin
    end

    describe "destroy action" do
      it_behaves_like "destroy feedback with feedback from own article"

      it "destroys feedback from article doesn't own" do
        id = feedback_from_not_own_article.id
        expect do
          delete "destroy", params: { id: id }
        end.to change(Feedback, :count)
        expect do
          Feedback.find(feedback_from_not_own_article.id)
        end.to raise_error(ActiveRecord::RecordNotFound)
        other_article = feedback_from_not_own_article.article
        expect(response).to redirect_to admin_article_feedback_index_path(other_article)
      end
    end

    describe "index security" do
      it "checks domain of the only param" do
        expect { get :index, params: { only: "evil_call" } }.not_to raise_error
        expect(assigns(:only_param)).to be_nil
      end
    end

    describe "#create" do
      def base_comment(options = {})
        { "body" => "a new comment", "author" => "Me", "url" => "https://bar.com/",
          "email" => "foo@bar.com" }.merge(options)
      end

      describe "by get access" do
        it "raises ActiveRecordNotFound if article doesn't exist" do
          expect do
            get "create", params: { article_id: 120_431, comment: base_comment }
          end.to raise_error(ActiveRecord::RecordNotFound)
        end

        it "does not create comment" do
          article = create(:article)
          expect do
            get "create", params: { article_id: article.id, comment: base_comment }
            expect(response).to redirect_to admin_article_feedback_index_path(article)
          end.not_to change(Comment, :count)
        end
      end

      describe "by post access" do
        it "raises ActiveRecord::RecordNotFound if article doesn't exist" do
          expect do
            post "create", params: { article_id: 123_104, comment: base_comment }
          end.to raise_error(ActiveRecord::RecordNotFound)
        end

        it "creates comment" do
          article = create(:article)
          expect do
            post "create", params: { article_id: article.id, comment: base_comment }
            expect(response).to redirect_to admin_article_feedback_index_path(article)
          end.to change(Comment, :count)
        end

        it "creates comment mark as ham" do
          article = create(:article)
          expect do
            post "create", params: { article_id: article.id, comment: base_comment }
            expect(response).to redirect_to admin_article_feedback_index_path(article)
          end.to change { Comment.ham.count }
        end
      end
    end

    describe "#edit" do
      it "renders edit form" do
        article = create(:article)
        comment = create(:comment, article: article)
        get "edit", params: { id: comment.id }
        expect(assigns(:comment)).to eq(comment)
        expect(assigns(:article)).to eq(article)
        expect(response).to be_successful
        expect(response).to render_template("edit")
      end
    end

    describe "#update" do
      it "updates comment if post request" do
        article = create(:article)
        comment = create(:comment, article: article)
        post "update", params: { id: comment.id,
                                 comment: { author: "Bob Foo2",
                                            url: "http://fakeurl.com",
                                            body: "updated comment" } }
        expect(response).to redirect_to admin_article_feedback_index_path(article)
        comment.reload
        expect(comment.body).to eq("updated comment")
      end

      it "does not update comment if get request" do
        comment = create(:comment)
        get "update", params: { id: comment.id,
                                comment: { author: "Bob Foo2",
                                           url: "http://fakeurl.com",
                                           body: "updated comment" } }
        expect(response).to redirect_to edit_admin_feedback_path(comment)
        comment.reload
        expect(comment.body).not_to eq("updated comment")
      end
    end
  end

  describe "publisher access" do
    let(:publisher) { create(:user, :as_publisher) }
    let(:article) { create(:article, user: publisher) }

    before do
      create(:blog)
      sign_in publisher
    end

    describe "#destroy" do
      it_behaves_like "destroy feedback with feedback from own article"

      it "does not destroy feedback doesn't own" do
        id = feedback_from_not_own_article.id
        post "destroy", params: { id: id }
        expect(response).to redirect_to admin_feedback_index_path
        expect do
          Feedback.find(id)
        end.not_to raise_error
      end
    end

    describe "#edit" do
      it "does not edit comment no own article" do
        get "edit", params: { id: feedback_from_not_own_article.id }
        expect(response).to redirect_to admin_feedback_index_path
      end

      it "edits comment if own article" do
        get "edit", params: { id: feedback_from_own_article.id }
        expect(response).to be_successful
        expect(response).to render_template("edit")
        expect(assigns(:comment)).to eq(feedback_from_own_article)
        expect(assigns(:article)).to eq(feedback_from_own_article.article)
      end
    end

    describe "#update" do
      it "updates comment if own article" do
        post "update", params: { id: feedback_from_own_article.id,
                                 comment: { author: "Bob Foo2",
                                            url: "http://fakeurl.com",
                                            body: "updated comment" } }
        article = feedback_from_own_article.article
        expect(response).to redirect_to admin_article_feedback_index_path(article)
        feedback_from_own_article.reload
        expect(feedback_from_own_article.body).to eq("updated comment")
      end

      it "does not update comment if not own article" do
        post "update", params: { id: feedback_from_not_own_article.id,
                                 comment: { author: "Bob Foo2",
                                            url: "http://fakeurl.com",
                                            body: "updated comment" } }
        expect(response).to redirect_to admin_feedback_index_path
        feedback_from_not_own_article.reload
        expect(feedback_from_not_own_article.body).not_to eq("updated comment")
      end
    end
  end

  describe "#bulkops" do
    let(:article) { create(:article, user: user) }

    before do
      create(:blog)
    end

    context "when signed in as an admin" do
      let(:user) { create(:user, :as_admin) }

      before do
        sign_in user
      end

      context "when destroying all spam" do
        it "delete all confirmed spam and redirects to the index" do
          create(:comment, state: :presumed_spam)
          create(:comment, state: :spam)
          create(:comment, state: :presumed_ham)
          create(:comment, state: :ham)
          post :bulkops, params: { bulkop_top: "Delete all spam" }
          aggregate_failures do
            expect(Feedback.count).to eq(3)
            expect(response).to redirect_to admin_feedback_index_path
          end
        end

        it "deletes all confirmed spam when given an article id" do
          create(:comment, state: :spam)
          create(:comment, state: :spam, article: article)

          post :bulkops, params: { bulkop_top: "Delete all spam", article_id: article.id }
          expect(Feedback.count).to eq(0)
        end

        it "redirects to the article when given an article id" do
          create(:comment, state: :spam)
          post :bulkops, params: { bulkop_top: "Delete all spam", article_id: article.id }
          expect(response).to redirect_to admin_article_feedback_index_url(article)
        end
      end

      context "when destroying selected items" do
        it "mark presumed spam comments as spam" do
          comment = create(:comment, state: :presumed_spam)
          post :bulkops, params: { bulkop_top: "Delete Checked Items",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect { comment.reload }.to raise_error ActiveRecord::RecordNotFound
        end
      end

      context "when marking items as spam" do
        it "mark presumed spam comments as spam" do
          comment = create(:comment, state: :presumed_spam)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Spam",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_spam
        end

        it "mark confirmed spam comments as spam" do
          comment = create(:comment, state: :spam)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Spam",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_spam
        end

        it "mark presumed ham comments as spam" do
          comment = create(:comment, state: :presumed_ham)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Spam",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_spam
        end

        it "mark ham comments as spam" do
          comment = create(:comment, state: :ham)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Spam",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_spam
        end
      end

      context "when marking items as ham" do
        it "mark presumed spam comments as ham" do
          comment = create(:comment, state: :presumed_spam)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Ham",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_ham
        end

        it "mark confirmed spam comments as ham" do
          comment = create(:comment, state: :spam)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Ham",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_ham
        end

        it "mark presumed ham comments as ham" do
          comment = create(:comment, state: :presumed_ham)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Ham",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_ham
        end

        it "mark ham comments as ham" do
          comment = create(:comment, state: :ham)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Ham",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_ham
        end
      end

      context "when confirming classification" do
        it "confirms presumed spam comments as spam" do
          comment = create(:comment, state: :presumed_spam)
          post :bulkops, params: { bulkop_top: "Confirm Classification of Checked Items",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_spam
        end

        it "confirms confirmed spam comments as spam" do
          comment = create(:comment, state: :spam)
          post :bulkops, params: { bulkop_top: "Confirm Classification of Checked Items",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_spam
        end

        it "confirms presumed ham comments as ham" do
          comment = create(:comment, state: :presumed_ham)
          post :bulkops, params: { bulkop_top: "Confirm Classification of Checked Items",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_ham
        end

        it "confirms ham comments as ham" do
          comment = create(:comment, state: :ham)
          post :bulkops, params: { bulkop_top: "Confirm Classification of Checked Items",
                                   feedback_check: { comment.id.to_s => "on" } }
          expect(comment.reload).to be_ham
        end
      end
    end

    context "when signed in as a publisher" do
      let(:user) { create(:user, :as_publisher) }

      before do
        sign_in user
      end

      context "when attempting to destroy all spam" do
        it "does nothing and redirects to index" do
          create(:comment, state: :spam)
          create(:comment, state: :spam, article: article)

          post :bulkops, params: { bulkop_top: "Delete all spam" }
          aggregate_failures do
            expect(Feedback.count).to eq(2)
            expect(response).to redirect_to admin_feedback_index_path
          end
        end

        it "does nothing and redirects to article when id is given" do
          create(:comment, state: :spam)
          create(:comment, state: :spam, article: article)

          post :bulkops, params: { bulkop_top: "Delete all spam", article_id: article.id }
          aggregate_failures do
            expect(Feedback.count).to eq(2)
            expect(response).to redirect_to admin_article_feedback_index_url(article)
          end
        end
      end

      context "when destroying selected items" do
        it "mark presumed spam comments as spam" do
          comment = create(:comment, state: :presumed_spam)
          owned_comment = create(:comment, state: :presumed_spam, article: article)
          post :bulkops, params: { bulkop_top: "Delete Checked Items",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect { comment.reload }.not_to raise_error
            expect { owned_comment.reload }.to raise_error ActiveRecord::RecordNotFound
          end
        end
      end

      context "when marking items as spam" do
        it "mark presumed spam comments on own article as spam" do
          comment = create(:comment, state: :presumed_spam)
          owned_comment = create(:comment, state: :presumed_spam, article: article)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Spam",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_presumed_spam
            expect(owned_comment.reload).to be_spam
          end
        end

        it "mark confirmed spam comments on own article as spam" do
          comment = create(:comment, state: :spam)
          owned_comment = create(:comment, state: :spam, article: article)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Spam",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_spam
            expect(owned_comment.reload).to be_spam
          end
        end

        it "mark presumed ham comments on own article as spam" do
          comment = create(:comment, state: :presumed_ham)
          owned_comment = create(:comment, state: :presumed_ham, article: article)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Spam",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_presumed_ham
            expect(owned_comment.reload).to be_spam
          end
        end

        it "mark ham comments on own article as spam" do
          comment = create(:comment, state: :ham)
          owned_comment = create(:comment, state: :ham, article: article)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Spam",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_ham
            expect(owned_comment.reload).to be_spam
          end
        end
      end

      context "when marking items as ham" do
        it "mark presumed spam comments on own article as ham" do
          comment = create(:comment, state: :presumed_spam)
          owned_comment = create(:comment, state: :presumed_spam, article: article)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Ham",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_presumed_spam
            expect(owned_comment.reload).to be_ham
          end
        end

        it "mark confirmed spam comments on own article as ham" do
          comment = create(:comment, state: :spam)
          owned_comment = create(:comment, state: :spam, article: article)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Ham",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_spam
            expect(owned_comment.reload).to be_ham
          end
        end

        it "mark presumed ham comments on own article as ham" do
          comment = create(:comment, state: :presumed_ham)
          owned_comment = create(:comment, state: :presumed_ham, article: article)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Ham",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_presumed_ham
            expect(owned_comment.reload).to be_ham
          end
        end

        it "mark ham comments on own article as ham" do
          comment = create(:comment, state: :ham)
          owned_comment = create(:comment, state: :ham, article: article)
          post :bulkops, params: { bulkop_top: "Mark Checked Items as Ham",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_ham
            expect(owned_comment.reload).to be_ham
          end
        end
      end

      context "when confirming classification" do
        it "confirms presumed spam comments on own article as spam" do
          comment = create(:comment, state: :presumed_spam)
          owned_comment = create(:comment, state: :presumed_spam, article: article)
          post :bulkops, params: { bulkop_top: "Confirm Classification of Checked Items",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_presumed_spam
            expect(owned_comment.reload).to be_spam
          end
        end

        it "confirms confirmed spam comments on own article as spam" do
          comment = create(:comment, state: :spam)
          owned_comment = create(:comment, state: :spam, article: article)
          post :bulkops, params: { bulkop_top: "Confirm Classification of Checked Items",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_spam
            expect(owned_comment.reload).to be_spam
          end
        end

        it "confirms presumed ham comments on own article as ham" do
          comment = create(:comment, state: :presumed_ham)
          owned_comment = create(:comment, state: :presumed_ham, article: article)
          post :bulkops, params: { bulkop_top: "Confirm Classification of Checked Items",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_presumed_ham
            expect(owned_comment.reload).to be_ham
          end
        end

        it "confirms ham comments on own article as ham" do
          comment = create(:comment, state: :ham)
          owned_comment = create(:comment, state: :ham, article: article)
          post :bulkops, params: { bulkop_top: "Confirm Classification of Checked Items",
                                   feedback_check: { comment.id.to_s => "on",
                                                     owned_comment.id => "on" } }
          aggregate_failures do
            expect(comment.reload).to be_ham
            expect(owned_comment.reload).to be_ham
          end
        end
      end
    end
  end
end
