require "minitest/autorun"
require "fileutils"
require "open3"
require "tmpdir"
require "yaml"

class RideTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def setup
    @root = Dir.mktmpdir("freewheel-test-")
    FileUtils.mkdir_p("#{@root}/bin")
    FileUtils.cp_r("#{ROOT}/lib", @root)
    %w[ride import].each { |name| FileUtils.cp("#{ROOT}/bin/#{name}", "#{@root}/bin") }
    FileUtils.mkdir_p("#{@root}/inbox")
    @photo = make_photo("first.jpg", "red")
    @replacement = make_photo("second.jpg", "blue")
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def make_photo(name, color)
    path = "#{@root}/#{name}"
    _, err, status = Open3.capture3("convert", "-size", "20x20", "xc:#{color}", path)
    raise err unless status.success?
    _, err, status = Open3.capture3("exiftool", "-overwrite_original", "-XMP:City=Testville", path)
    raise err unless status.success?
    path
  end

  def cli(*args)
    Open3.capture3("ruby", "#{@root}/bin/ride", *args, chdir: @root)
  end

  def assert_success(*args)
    out, err, status = cli(*args)
    assert status.success?, "#{out}\n#{err}"
    out
  end

  def assert_failure(*args)
    out, err, status = cli(*args)
    refute status.success?, out
    err
  end

  def entry
    Dir["#{@root}/site/_rides/*/*.md"].first
  end

  def test_create_update_and_delete
    assert_success("create", "2026-04-02", "first.jpg", "https://www.wikiloc.com/trail/1")
    assert File.exist?(@photo), "source picture should remain in place"
    original_entry = File.read(entry)
    data = YAML.safe_load(original_entry)
    assert_equal "2026-04-02", data["taken"]
    assert_equal "Testville", data["location"]
    assert_equal "https://www.wikiloc.com/trail/1", data["route"]
    image = "#{@root}/site#{data.fetch('image')}"
    thumb = "#{@root}/site#{data.fetch('thumb')}"
    archive = Dir["#{@root}/originals/*/*"].first
    assert File.file?(image)
    assert File.file?(thumb)
    assert File.file?("#{archive}/first.jpg")
    old_image = File.binread(image)

    File.open(entry, "a") { |f| f.write("\nBody remains\n") }
    assert_success("update", "2026-04-02", "https://wikiloc.com/trail/2")
    assert_includes File.read(entry), "Body remains"
    assert_equal old_image, File.binread(image)
    assert_equal "https://wikiloc.com/trail/2", YAML.safe_load(File.read(entry))["route"]

    assert_success("update", "2026-04-02", "second.jpg")
    refute_equal old_image, File.binread(image)
    updated = YAML.safe_load(File.read(entry))
    assert_equal "https://wikiloc.com/trail/2", updated["route"]
    assert_equal data["location"], updated["location"]
    assert_equal data["sort_key"], updated["sort_key"]
    assert_equal 2, Dir.children(archive).size
    assert File.exist?(@replacement)

    deleted_entry = entry
    assert_success("delete", "2026-04-02")
    refute File.exist?(deleted_entry)
    refute File.exist?(image)
    refute File.exist?(thumb)
    refute File.exist?(archive)
    assert File.exist?(@photo)
    assert File.exist?(@replacement)
  end

  def test_invalid_inputs_and_ambiguity_leave_files_unchanged
    assert_match(/Expected/, assert_failure("create", "2026-02-30", "first.jpg"))
    assert_match(/Wikiloc/, assert_failure("create", "2026-04-02", "first.jpg", "https://example.com/a"))
    assert_success("create", "2026-04-02", "first.jpg")
    before = File.binread(entry)
    assert_match(/already exists/, assert_failure("create", "2026-04-02", "second.jpg"))
    assert_match(/Wikiloc/, assert_failure("update", "2026-04-02", "http://wikiloc.com/a"))
    assert_match(/regular picture/, assert_failure("update", "2026-04-02", "missing.jpg"))
    assert_equal before, File.binread(entry)
    second_entry = entry.sub(/-[0-9a-f]{16}\.md\z/, "-0123456789abcdef.md")
    FileUtils.cp(entry, second_entry)
    assert_match(/Multiple rides/, assert_failure("update", "2026-04-02", "https://wikiloc.com/a"))
    assert_match(/Multiple rides/, assert_failure("delete", "2026-04-02"))
    assert File.exist?(entry)
    assert File.exist?(second_entry)
    assert_match(/No ride found/, assert_failure("delete", "2026-04-03"))
  end

  def test_combined_update_and_conversion_failure
    assert_success("create", "2026-04-02", "first.jpg")
    assert_success("update", "2026-04-02", "second.jpg", "https://wikiloc.com/trail/2")
    before = File.binread(entry)
    data = YAML.safe_load(before)
    image = "#{@root}/site#{data.fetch('image')}"
    before_image = File.binread(image)
    archive = Dir["#{@root}/originals/*/*"].first
    archived_files = Dir.children(archive).sort
    assert_equal "https://wikiloc.com/trail/2", data["route"]

    File.write("#{@root}/broken.jpg", "not a picture")
    assert_failure("update", "2026-04-02", "broken.jpg", "https://wikiloc.com/trail/3")
    assert_equal before, File.binread(entry)
    assert_equal before_image, File.binread(image)
    assert_equal archived_files, Dir.children(archive).sort
  end

  def test_existing_importer_still_imports
    _, err, status = Open3.capture3("exiftool", "-overwrite_original",
      "-DateTimeOriginal=2026:04:02 12:00:00", @photo)
    assert status.success?, err
    FileUtils.cp(@photo, "#{@root}/inbox/photo.jpg")
    File.write("#{@root}/inbox/photo.txt", "https://wikiloc.com/trail/1\n")
    out, err, status = Open3.capture3("ruby", "#{@root}/bin/import", chdir: @root)
    assert status.success?, "#{out}\n#{err}"
    assert_equal "https://wikiloc.com/trail/1", YAML.safe_load(File.read(entry))["route"]
    refute File.exist?("#{@root}/inbox/photo.jpg")
    assert File.exist?(Dir["#{@root}/originals/*/*/photo.jpg"].first)
  end

  def test_import_rejects_all_photos_sharing_a_date_but_imports_other_dates
    [[@photo, "2026:04:02 12:00:00"], [@replacement, "2026:04:02 13:00:00"]].each do |photo, stamp|
      _, err, status = Open3.capture3("exiftool", "-overwrite_original", "-DateTimeOriginal=#{stamp}", photo)
      assert status.success?, err
    end
    another = make_photo("third.jpg", "green")
    _, err, status = Open3.capture3("exiftool", "-overwrite_original",
      "-CreateDate=2026:04:03 12:00:00", another)
    assert status.success?, err
    [@photo, @replacement, another].each { |photo| FileUtils.cp(photo, "#{@root}/inbox/") }
    File.write("#{@root}/inbox/first.txt", "https://wikiloc.com/trail/1\n")

    _, err, status = Open3.capture3("ruby", "#{@root}/bin/import", chdir: @root)
    refute status.success?
    assert_match(/Multiple pictures in inbox for 2026-04-02/, err)
    assert File.exist?("#{@root}/inbox/first.jpg")
    assert File.exist?("#{@root}/inbox/second.jpg")
    assert File.exist?("#{@root}/inbox/first.txt")
    refute File.exist?("#{@root}/inbox/third.jpg")
    assert_equal ["2026-04-03"], Dir["#{@root}/site/_rides/*/*.md"].map { |path| YAML.safe_load_file(path)["taken"] }
  end

  def test_import_rejects_date_with_existing_ride
    assert_success("create", "2026-04-02", "first.jpg")
    before = File.binread(entry)
    _, err, status = Open3.capture3("exiftool", "-overwrite_original",
      "-DateTimeOriginal=2026:04:02 13:00:00", @replacement)
    assert status.success?, err
    FileUtils.cp(@replacement, "#{@root}/inbox/second.jpg")

    _, err, status = Open3.capture3("ruby", "#{@root}/bin/import", chdir: @root)
    refute status.success?
    assert_match(/ride already exists for 2026-04-02/, err)
    assert File.exist?("#{@root}/inbox/second.jpg")
    assert_equal before, File.binread(entry)
    assert_equal 1, Dir["#{@root}/site/_rides/*/*.md"].size
  end
end
