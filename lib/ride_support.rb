require "json"
require "uri"
require "open3"

module RideSupport
  def run(*args)
    out, err, status = Open3.capture3(*args)
    raise err.strip unless status.success?
    out
  end

  def position(lat, lon)
    a, b = [lat, lon].map { |v| v * Math::PI / 180 }
    [Math.cos(a)*Math.cos(b), Math.cos(a)*Math.sin(b), Math.sin(a)]
  end

  def location(tags)
    city = [tags["City"], tags["Sub-location"], tags["LocationName"]].find { |v| !v.to_s.strip.empty? }
    return [city, tags["Country"]].compact.uniq.join(", ") if city
    lat, lon = tags.values_at("GPSLatitude", "GPSLongitude")
    raise "Missing city or GPS" unless (-90..90).cover?(lat) && (-180..180).cover?(lon)
    raise "Run bin/places first" unless File.exist?(".cache/places.tsv")
    @places ||= File.foreach(".cache/places.tsv").map do |line|
      name, a, b, country = line.chomp.split("\t")
      [*position(Float(a), Float(b)), "#{name}, #{country}"]
    end
    x,y,z = position(lat,lon)
    nearest = @places.max_by { |a,b,c,_| a*x + b*y + c*z }
    raise "Empty gazetteer" unless nearest
    "Near #{nearest.last}"
  end

  def validate_url(url)
    uri = URI.parse(url)
    raise "Expected a Wikiloc HTTPS URL" unless uri.is_a?(URI::HTTPS) && !uri.userinfo &&
      uri.host.to_s.match?(/\A(?:[a-z0-9-]+\.)*wikiloc\.com\z/i) && uri.path.size > 1
    url
  rescue URI::InvalidURIError
    raise "Expected a Wikiloc HTTPS URL"
  end

  def photo_tags(photo)
    JSON.parse(run("exiftool","-j","-n","-DateTimeOriginal","-CreateDate","-GPSLatitude",
      "-GPSLongitude","-City","-Country","-Sub-location","-LocationName",photo)).first
  end

  def resize_photo(photo, directory)
    full = "#{directory}/full.jpg"
    run("convert","#{photo}[0]","-auto-orient","-colorspace","sRGB","-resize","2560x2560>",
      "-strip","-quality","88",full)
    run("convert",full,"-resize","640x640>","-strip","-quality","82","#{directory}/small.jpg")
  end
end
