# frozen_string_literal: true

require "marcel"

class ResourceUploader < CarrierWave::Uploader::Base
  include CarrierWave::MiniMagick

  before :process, :check_content_type!

  process :fix_exif_rotation, if: :image?
  process :strip, if: :image?

  def content_type_allowlist
    [
      "image/jpeg",
      "image/gif",
      "image/png",
      %r{audio/},
      %r{video/},
      "text/plain"
    ]
  end

  def extension_allowlist
    %w(jpg jpeg gif png
       mp3 ogg
       mp4 mov
       txt)
  end

  def store_dir
    "files/#{model.class.to_s.underscore}/#{model.id}"
  end

  version :thumb, if: :image? do
    process dynamic_resize_to_fit: :thumb
  end

  version :medium, if: :image? do
    process dynamic_resize_to_fit: :medium
  end

  version :avatar, if: :image? do
    process dynamic_resize_to_fit: :avatar
  end

  def dynamic_resize_to_fit(size)
    resize_setting = model.blog.send(:"image_#{size}_size").to_i

    resize_to_fit(resize_setting, resize_setting)
  end

  def strip
    manipulate! do |img|
      img.strip
      img = yield(img) if block_given?
      img
    end
  end

  def fix_exif_rotation
    manipulate! do |img|
      img.auto_orient
      img = yield(img) if block_given?
      img
    end
  end

  def image?(new_file)
    content_type = new_file.content_type
    content_type&.include?("image")
  end

  def check_content_type!(new_file)
    detected_type = if image? new_file
                      type_from_content(new_file)
                    else
                      type_from_name(new_file)
                    end
    if detected_type != new_file.content_type
      raise CarrierWave::IntegrityError, "has MIME type mismatch"
    end
  end

  private

  def type_from_content(new_file)
    Marcel::MimeType.for Pathname.new(new_file.path)
  end

  def type_from_name(new_file)
    Marcel::MimeType.for Pathname.new(new_file.path), name: new_file.filename
  end
end
