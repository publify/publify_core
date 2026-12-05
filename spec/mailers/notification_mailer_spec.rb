# frozen_string_literal: true

require "rails_helper"

RSpec.describe NotificationMailer, type: :mailer do
  let!(:blog) { create(:blog) }
  let(:user) { create(:user, email: "reader@example.com") }

  describe "#article" do
    let(:article) do
      create(:article, blog: blog, title: "My Great Post", body: "It's great")
    end
    let(:mail) { described_class.article(article, user) }

    it "sends to the user's email address" do
      expect(mail.to).to eq [user.email]
    end

    it "sends from the blog's configured address" do
      expect(mail.from).to eq [blog.email_from]
    end

    it "includes the blog name and article title in the subject" do
      expect(mail.subject).to eq "[#{blog.blog_name}] New article: #{article.title}"
    end

    it "sets the X-Mailer header" do
      expect(mail["X-Mailer"].value).to eq "Publify #{PublifyCore::VERSION}"
    end

    it "includes the article title in the body" do
      expect(mail.body.encoded).to include(article.title)
    end

    it "includes the blog name in the body" do
      expect(mail.body.encoded).to include(blog.blog_name)
    end

    it "includes the article body in the body" do
      expect(mail.body.encoded).to include(article.body)
    end

    context "with a password-protected article" do
      let(:article) do
        create(:article, blog: blog, title: "My Hidden Post", password: "shhhh",
                         body: "Secretish")
      end

      it "includes the blog name and article title in the subject" do
        expect(mail.subject).to eq "[#{blog.blog_name}] New article: #{article.title}"
      end

      it "includes the article title in the body" do
        expect(mail.body.encoded).to include(article.title)
      end

      it "includes the blog name in the body" do
        expect(mail.body.encoded).to include(blog.blog_name)
      end

      it "does not include the article body in the body" do
        expect(mail.body.encoded).not_to include(article.body)
      end
    end
  end

  describe "#comment" do
    let(:article) { create(:article, blog: blog, title: "Commented Article") }
    let(:comment) do
      create(:comment, article: article, author: "Alice", body: "Great post!")
    end
    let(:mail) { described_class.comment(comment, user) }

    it "sends to the user's email address" do
      expect(mail.to).to eq [user.email]
    end

    it "sends from the blog's configured address" do
      expect(mail.from).to eq [blog.email_from]
    end

    it "includes the blog name and article title in the subject" do
      expect(mail.subject).to eq "[#{blog.blog_name}] New comment on #{article.title}"
    end

    it "sets the X-Mailer header" do
      expect(mail["X-Mailer"].value).to eq "Publify #{PublifyCore::VERSION}"
    end

    it "includes the commenter's name in the body" do
      expect(mail.body.encoded).to include(comment.author)
    end

    it "includes the article title in the body" do
      expect(mail.body.encoded).to include(article.title)
    end

    it "includes the blog name in the body" do
      expect(mail.body.encoded).to include(blog.blog_name)
    end
  end

  describe "#notif_user" do
    let(:mail) { described_class.notif_user(user) }

    it "sends to the user's email address" do
      expect(mail.to).to eq [user.email]
    end

    it "sends from the blog's configured address" do
      expect(mail.from).to eq [blog.email_from]
    end

    it "includes the blog name in the subject" do
      expect(mail.subject).to eq "[#{blog.blog_name}] Welcome to Publify"
    end

    it "sets the X-Mailer header" do
      expect(mail["X-Mailer"].value).to eq "Publify #{PublifyCore::VERSION}"
    end

    it "includes the user's login in the body" do
      expect(mail.body.encoded).to include(user.login)
    end

    it "includes the blog name in the body" do
      expect(mail.body.encoded).to include(blog.blog_name)
    end
  end
end
