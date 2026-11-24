// Runs inside the config page, so it can't use anything from index.js.
module.exports = function () {
  var clayConfig = this;

  // Keep these in step with defaultApiRegex and parseCustomApiResponse in index.js, so the
  // test shows what the watch would.
  var DEFAULT_API_REGEX = /"summary"\s*:\s*"?([^"]+)"?/;
  var API_TEST_TIMEOUT_MS = 15000;
  var API_TEST_PREVIEW_CHARS = 300;

  // Slots 9 and 10 only exist in the high density layout, so they're hidden while low
  // density is picked.
  function toggleHighDensitySlots() {
    var high = this.get() !== "low";
    ["ActiveSlots9", "ActiveSlots10"].forEach(function (key) {
      var item = clayConfig.getItemByMessageKey(key);
      if (high) {
        item.show();
      } else {
        item.hide();
      }
    });
  }

  function parseCustomApiResponse(body, regex) {
    var match = regex.exec(body);
    if (match && match[1]) {
      return match[1].toString().toUpperCase().substring(0, 12);
    }
    try {
      var res = JSON.parse(body);
      var value = res.text || res.summary || res.status || res.value;
      return (
        String(value || "")
          .toUpperCase()
          .substring(0, 12) || "NO DATA"
      );
    } catch (_) {
      return body.toString().toUpperCase().substring(0, 12);
    }
  }

  function escapeHtml(text) {
    return String(text)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;");
  }

  function showApiTestResult(lines) {
    var result = clayConfig.getItemById("testApiResult");
    result.set(lines.map(escapeHtml).join("<br>"));
    result.show();
  }

  // The request comes from this page rather than the phone's JS, so an API that doesn't send
  // CORS headers fails here even though the watch can read it.
  function testCustomApi() {
    var button = this;
    var label = button.get();
    var url = clayConfig.getItemByMessageKey("CustomApiUrl").get();
    var regexSource = clayConfig.getItemByMessageKey("CustomApiRegex").get();
    var auth = clayConfig.getItemByMessageKey("CustomApiAuth").get();
    var regex = DEFAULT_API_REGEX;
    var notes = [];

    if (url.indexOf("https://") !== 0) {
      showApiTestResult(["[API] >> API ERR", "The URL has to start with https://"]);
      return;
    }
    if (regexSource) {
      try {
        regex = new RegExp(regexSource);
      } catch (_) {
        notes.push("The regex doesn't compile, so the default one is used.");
      }
    }

    function finish(lines) {
      button.set(label);
      button.enable();
      showApiTestResult(lines.concat(notes));
    }

    button.set("Testing...");
    button.disable();

    var xhr = new XMLHttpRequest();
    xhr.timeout = API_TEST_TIMEOUT_MS;
    xhr.onload = function () {
      var body = this.responseText;
      var lines = ["HTTP " + this.status];
      if (this.status >= 200 && this.status < 300 && body) {
        lines.push("[API] >> " + parseCustomApiResponse(body, regex));
      } else {
        lines.push("[API] >> API OFFLINE");
      }
      if (body) {
        lines.push(
          "Response: " +
            body.substring(0, API_TEST_PREVIEW_CHARS) +
            (body.length > API_TEST_PREVIEW_CHARS ? "..." : "")
        );
      }
      finish(lines);
    };
    xhr.onerror = function () {
      finish([
        "Couldn't reach the endpoint from this page.",
        "If the API doesn't allow browser requests (CORS), the watch may still read it fine.",
      ]);
    };
    xhr.ontimeout = function () {
      finish(["No response after " + API_TEST_TIMEOUT_MS / 1000 + " s."]);
    };
    xhr.open("GET", url);
    if (auth) {
      xhr.setRequestHeader("Authorization", auth);
    }
    xhr.send();
  }

  clayConfig.on(clayConfig.EVENTS.AFTER_BUILD, function () {
    var density = clayConfig.getItemByMessageKey("Density");
    toggleHighDensitySlots.call(density);
    density.on("change", toggleHighDensitySlots);

    clayConfig.getItemById("testApiResult").hide();
    clayConfig.getItemById("testApi").on("click", testCustomApi);
  });
};
