# frozen_string_literal: true

# The regional check's official layers (benchmark/regional/README.md),
# fetched whole (a jurisdiction, a box or a list of towns), page by page, into data/regional/<region>/ (gitignored,
# never committed). Each feature is kept as its class and geometry only:
# parcel layers carry owner names, which never reach the cache.
module CurtilageBenchmark
  DC_GIS = "https://maps2.dcgis.dc.gov/dcgis/rest/services/DCGIS_DATA"
  # DC Planimetrics 2023 roads, FEATURECODE => class: medians, islands and
  # intersections are part of the roadway.
  DC_ROAD_CLASSES = { 1050 => "road", 1055 => "road", 1056 => "road", 1057 => "road", 1058 => "road",
                      1060 => "alley", 1065 => "driveway", 1070 => "parking", 1090 => "road", 1091 => "road",
                      1092 => "road", 1093 => "road" }.freeze
  # DC Planimetrics 2023 buildings, FEATURECODE => class: memorials,
  # bleachers and fountains are other structures.
  DC_BUILDING_CLASSES = { 2000 => "building", 2010 => "structure", 2020 => "structure", 2030 => "parking_garage",
                          2040 => "structure", 2050 => "canopy" }.freeze
  DRCOG = "https://gis.drcog.org/server/rest/services/RDC"
  DENVER_BOX = [-105.03, 39.65, -104.87, 39.76].freeze # central and south-east Denver: downtown to suburban streets
  # DRCOG 2024 roofprints, Bldg_Type => class (the rest are buildings).
  DENVER_BUILDING_CLASSES = Hash.new("building").merge("Garage/Shed" => "shed", "Parking Structure" => "parking_garage",
                                                       "Tank" => "structure", "Foundation/Ruin" => "structure").freeze
  CT_GIS = "https://services3.arcgis.com/3FL1kr7L4LvwA2Kb/arcgis/rest/services"
  CT_TOWNS = %w[Hartford Waterbury Norwalk Danbury Milford Manchester].freeze # urban to suburban
  # Connecticut 2023 impervious, CateTitle => class; sports grounds, pools
  # and railways aren't used.
  CT_CLASSES = { "building" => "building", "driveway" => "driveway", "parking" => "parking", "road" => "road",
                 "bridge" => "road", "sidewalk" => "sidewalk", "pavement" => "paved" }.freeze
  AUSTIN = "https://data.austintexas.gov/resource" # Socrata: paged by row id, not OBJECTID
  AUSTIN_BOX = [-97.80, 30.20, -97.66, 30.42].freeze # central Austin to its north and south suburban corridors
  # Austin Impervious Cover 2023, FEATURE => class; patios, decks, pools,
  # trails and the like aren't used.
  AUSTIN_CLASSES = { "Structure" => "building", "Paved Parking" => "parking", "Unpaved Parking" => "parking",
                     "Paved Driveway" => "driveway", "Unpaved Driveway" => "driveway", "Pavement" => "paved",
                     "Paved Road" => "road", "Unpaved Road" => "road", "Median > 10 Feet" => "road",
                     "Bridge" => "road", "Paved Alley" => "alley", "Unpaved Alley" => "alley",
                     "Sidewalk" => "sidewalk" }.freeze
  REGIONAL_LAYERS = {
    "dc" => [
      { name: "roads", url: "#{DC_GIS}/Planimetrics_2023/MapServer/10", field: "FEATURECODE",
        classes: DC_ROAD_CLASSES, page: 500 },
      { name: "sidewalks", url: "#{DC_GIS}/Planimetrics_2023/MapServer/11", class: "sidewalk", page: 250 },
      { name: "buildings", url: "#{DC_GIS}/Planimetrics_2023/MapServer/1", field: "FEATURECODE",
        classes: DC_BUILDING_CLASSES },
      { name: "parcels", url: "#{DC_GIS}/Property_and_Land/MapServer/40", class: "parcel" },
    ],
    "denver" => [
      { name: "parking", url: "#{DRCOG}/PLANIMETRICS_2024_PAVED_PARKING_TOTAL/MapServer/0", class: "parking" },
      { name: "driveways", url: "#{DRCOG}/PLANIMETRICS_2024_POLYGON_DRIVEWAYS_TOTAL/MapServer/0", class: "driveway" },
      { name: "roads", url: "#{DRCOG}/PLANIMETRICS_2024_EDGE_PAVEMENT_POLYGON_TOTAL/MapServer/0", class: "road",
        page: 250 },
      { name: "sidewalks", url: "#{DRCOG}/PLANIMETRICS_2024_POLYGON_SIDEWALKS_TOTAL/MapServer/0", class: "sidewalk",
        page: 500 },
      { name: "buildings", url: "#{DRCOG}/PLANIMETRICS_2024_BUILDING_ROOFPRINTS_TOTAL/MapServer/0",
        field: "Bldg_Type", classes: DENVER_BUILDING_CLASSES },
      { name: "parcels", url: "https://services1.arcgis.com/zdB7qR0BtYrg0Xpl/arcgis/rest/services/ODC_PROP_PARCELS_A/FeatureServer/245",
        class: "parcel" },
    ].map { |l| l.merge(box: DENVER_BOX) },
    "ct" => [
      { name: "impervious", url: "#{CT_GIS}/Impervious_Surface_Land_Connecticut_2023/FeatureServer/1",
        field: "CateTitle", classes: CT_CLASSES, where: "TOWN_NAME IN (#{CT_TOWNS.map { |t| "'#{t}'" }.join(", ")})" },
      { name: "parcels", url: "#{CT_GIS}/Connecticut_State_Parcel_Layer_2023/FeatureServer/0", class: "parcel",
        where: "Town_Name IN (#{CT_TOWNS.map { |t| "'#{t}'" }.join(", ")})" },
    ],
    "austin" => [
      { name: "impervious", url: "#{AUSTIN}/scq8-2cei.geojson", field: "feature", classes: AUSTIN_CLASSES },
      { name: "parcels", url: "#{AUSTIN}/7vsm-dvxg.geojson", class: "parcel" }, # Land Use Inventory: one per parcel
    ].map { |l| l.merge(box: AUSTIN_BOX, socrata: true, page: 2000) },
  }.freeze
  REGIONAL_PAGE = 1000
  REGIONAL_MIN_PAGE = 50
  REGIONAL_TRIES = 4
  REGIONAL_RETRY_S = 10
  REGIONAL_MAX_VERTICES = 20_000

  module_function

  def regional_dir(region) = File.join(ROOT, "data", "regional", region)

  # Fetches every layer of the region not fetched yet, recording each one's
  # source, date, feature count and SHA256 in manifest.json. A fetch cut
  # off (big layers take hours) carries on from its last page next time.
  def fetch_regional(region, dir: regional_dir(region))
    layers = REGIONAL_LAYERS.fetch(region) { raise ArgumentError, "no regional layers for #{region.inspect}" }
    FileUtils.mkdir_p(dir)
    path = File.join(dir, "manifest.json")
    manifest = File.exist?(path) ? JSON.parse(File.read(path)) : {}
    layers.reject { |l| manifest.key?(l[:name]) }.each do |layer|
      manifest[layer[:name]] = fetch_to_file(layer, File.join(dir, "#{layer[:name]}.ndjson"))
      File.write(path, "#{JSON.pretty_generate(manifest)}\n")
    end
    manifest
  end

  # The layer into file, through file.part and its state; returns its manifest entry.
  def fetch_to_file(layer, file)
    state = "#{file}.part.state"
    progress = File.exist?(state) && File.exist?("#{file}.part") ? JSON.parse(File.read(state)) : nil
    File.truncate("#{file}.part", progress["bytes"]) if progress # drops a page cut off before its state was saved
    kept, dropped = File.open("#{file}.part", progress ? "a" : "w") { |out| fetch_layer(layer, out, progress, state) }
    File.rename("#{file}.part", file)
    FileUtils.rm_f(state)
    { "source" => layer[:url], "fetched_at" => Time.now.utc.iso8601, "features" => kept, "dropped" => dropped,
      "sha256" => Digest::SHA256.file(file).hexdigest }
  end

  # Writes the layer's features to out, one JSON object per line; returns
  # [kept, dropped]. Each page asks for OBJECTIDs past the last page's (a
  # deep offset slows servers down page by page); a page that doesn't move
  # past it (a server ignoring the filter) stops the fetch. After each page
  # the progress goes to the state file; given progress, the fetch carries on.
  def fetch_layer(layer, out, progress = nil, state = nil)
    progress ||= { "last" => layer[:socrata] ? nil : -1, "kept" => 0, "dropped" => 0 }
    where = layer.fetch(:where, "1=1")
    page = layer.fetch(:page, REGIONAL_PAGE)
    loop do
      after = progress["last"]
      asked = if layer[:socrata] then layer.merge(after: after)
              else layer.merge(where: "(#{where}) AND OBJECTID > #{Integer(after)}")
              end
      doc, page = regional_page(asked, 0, page)
      features = Array(doc["features"])
      progress["last"] = moved_on(layer, features, after)
      write_page(layer, features, out, progress, state)
      break unless more?(doc, features, page)
    end
    progress.values_at("kept", "dropped")
  end

  def write_page(layer, features, out, progress, state)
    rows = features.filter_map { |f| regional_row(layer, f) }
    rows.each { |row| out.puts(JSON.generate(row)) }
    progress["kept"] += rows.size
    progress["dropped"] += features.size - rows.size
    return unless state

    out.flush
    progress["bytes"] = out.pos
    File.write(state, JSON.generate(progress))
  end

  # Servers say there's more at the top (ArcGIS Server) or in properties
  # (ArcGIS Online); a full page means more either way.
  def more?(doc, features, page)
    return false if features.empty?

    doc["exceededTransferLimit"] || doc.dig("properties", "exceededTransferLimit") || features.size >= page
  end

  # The page's highest OBJECTID, after checking it starts past last. Socrata
  # row ids sort by the server's collation, not Ruby's, so a page is only
  # checked not to hold the last one again; the last row is the page's last.
  def moved_on(layer, features, last)
    if layer[:socrata]
      ids = features.map { |f| socrata_id(f) }
      repeated = ids.include?(last)
    else
      ids = features.map { |f| f.dig("properties", "OBJECTID").to_i }
      repeated = ids.any? && ids.min <= last
    end
    raise "#{URI(layer[:url]).host}: page after id #{last} repeats earlier features" if repeated
    return ids.last || last if layer[:socrata]

    ids.max || last
  end

  # A row id goes back into the next query, so it must look like one.
  def socrata_id(feature)
    id = feature.dig("properties", ":id").to_s
    raise "not a Socrata row id: #{id[0, 40].inspect}" unless id.match?(/\Arow-[a-z0-9._~-]{1,40}\z/i)

    id
  end

  # [answer, page size]: an answer over the size cap is asked for again
  # with half as many features, down to REGIONAL_MIN_PAGE.
  # A server error, timeout or dropped connection (big layers hit passing
  # ones) is tried again, REGIONAL_TRIES times in all, a little later each time.
  def regional_page(layer, offset, page, tries: REGIONAL_TRIES)
    uri = if layer[:socrata] then URI("#{layer[:url]}?#{URI.encode_www_form(socrata_query(layer, page))}")
          else URI("#{layer[:url]}/query?#{URI.encode_www_form(regional_query(layer, offset, page))}")
          end
    doc = arcgis_get(uri)
    if doc["error"]
      error = doc["error"].is_a?(Hash) ? doc["error"] : doc
      raise "#{uri.host}: #{error["message"]} (#{error["code"]})"
    end

    [doc, page]
  rescue AnswerTooBig
    raise if page <= REGIONAL_MIN_PAGE

    regional_page(layer, offset, page / 2, tries: tries)
  rescue RuntimeError, Net::OpenTimeout, Net::ReadTimeout, SocketError, JSON::ParserError, OpenSSL::SSL::SSLError,
         EOFError, Errno::ECONNRESET
    raise if tries <= 1

    sleep(REGIONAL_RETRY_S * (REGIONAL_TRIES - tries + 1))
    regional_page(layer, offset, page, tries: tries - 1)
  end

  def regional_query(layer, offset, page)
    query = { where: layer.fetch(:where, "1=1"), outFields: ["OBJECTID", layer[:field]].compact.join(","),
              returnGeometry: true, outSR: 4326, geometryPrecision: 7, orderByFields: "OBJECTID", resultOffset: offset,
              resultRecordCount: page, f: "geojson" }
    if layer[:box]
      query.merge!(geometry: layer[:box].join(","), geometryType: "esriGeometryEnvelope", inSR: 4326,
                   spatialRel: "esriSpatialRelIntersects")
    end
    query
  end

  # The layer's box, its classes and rows past the last one, in row id order.
  def socrata_query(layer, page)
    west, south, east, north = layer.fetch(:box).map { |v| Float(v) }
    where = ["within_box(the_geom, #{north}, #{west}, #{south}, #{east})"]
    where << "#{layer[:field]} IN (#{layer[:classes].keys.map { |k| "'#{k}'" }.join(", ")})" if layer[:classes]
    where << ":id > '#{layer[:after]}'" if layer[:after]
    { "$select" => [":id", layer[:field], "the_geom"].compact.join(", "), "$where" => where.join(" AND "),
      "$order" => ":id", "$limit" => page }
  end

  # { "class" =>, "geometry" => } for a polygon of a known class, else nil.
  # Map data is untrusted: oversized or malformed outlines are dropped.
  def regional_row(layer, feature)
    geometry = feature["geometry"]
    klass = layer[:class] || layer[:classes][feature.dig("properties", layer[:field])]
    return nil unless klass && geometry.is_a?(Hash) && %w[Polygon MultiPolygon].include?(geometry["type"]) &&
                      geometry["coordinates"].is_a?(Array)

    vertices = geometry["coordinates"].flatten.size / 2
    vertices <= REGIONAL_MAX_VERTICES ? { "class" => klass, "geometry" => geometry } : nil
  end
end
