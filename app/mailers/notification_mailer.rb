# frozen_string_literal: true

class NotificationMailer < ApplicationMailer
  helper :base
  layout nil

  def article(article, user)
    @user = user
    @this_blog = article.blog
    @article = article
    build_mail @this_blog, @user, "New article: #{article.title}"
  end

  def comment(comment, user)
    @user = user
    @this_blog = comment.blog
    @comment = comment
    build_mail @this_blog, @user, "New comment on #{comment.article.title}"
  end

  def notif_user(user)
    @user = user
    # TODO: Make user blog-dependent
    @this_blog = Blog.first
    build_mail @this_blog, @user, "Welcome to Publify"
  end

  private

  def make_subject(blog, subject)
    "[#{blog.blog_name}] #{subject}"
  end

  def build_mail(blog, user, subject)
    headers["X-Mailer"] = "Publify #{PublifyCore::VERSION}"
    mail(from: blog.email_from,
         to: user.email,
         subject: make_subject(blog, subject))
  end
end
