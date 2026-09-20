var BASE = "http://127.0.0.1:8099";

function get(path) {
  return __host.fetch({ url: BASE + path, method: "GET" }).then(function (response) {
    if (response.status !== 200) {
      var error = new Error("fixture " + path + " returned " + response.status);
      error.status = response.status;
      throw error;
    }
    return JSON.parse(response.text);
  });
}

globalThis.__source = {
  search: function (query) {
    var name = query.route || (query.text ? "query" : "trending");
    return get("/api/search/" + name + ".json");
  },

  details: function (seriesSlug) {
    return get("/api/series/" + seriesSlug + "/details.json");
  },

  chapters: function (seriesSlug) {
    return get("/api/series/" + seriesSlug + "/chapters.json");
  },

  content: function (seriesSlug, chapterSlug) {
    return get("/api/series/" + seriesSlug + "/content/" + chapterSlug + ".json");
  },
};
