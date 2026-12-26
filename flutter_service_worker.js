'use strict';
const MANIFEST = 'flutter-app-manifest';
const TEMP = 'flutter-temp-cache';
const CACHE_NAME = 'flutter-app-cache';

const RESOURCES = {"index.html": "069e1398874b5da09ace9139c5f93a52",
"/": "069e1398874b5da09ace9139c5f93a52",
"manifest.json": "3a96c0c9912da215636680df5a91c85b",
"version.json": "deb0efe66900b5522fb7839aca3c84b1",
"flutter.js": "83d881c1dbb6d6bcd6b42e274605b69c",
"assets/AssetManifest.bin": "1b3e4f19e11d2314a4791742878bf607",
"assets/fonts/MaterialIcons-Regular.otf": "8f52c36273a815f3fdd34f476fb6cd49",
"assets/NOTICES": "7902f944968227c8aa26aaef12d428e2",
"assets/AssetManifest.bin.json": "7148c901faf875f97a4aa97dcc9930c2",
"assets/assets/fonts/DancingScript_700Bold.ttf": "1803686a822e2b10ecd6909227cb8d25",
"assets/assets/fonts/CormorantGaramond_500Medium_Italic.ttf": "00fba85f30cf1c8ce55b2655eafd9289",
"assets/assets/fonts/DancingScript_600SemiBold.ttf": "3d52bed05c9e88e6b9605ddcf6db06ac",
"assets/assets/fonts/CormorantGaramond_500Medium.ttf": "a658532edc2b8919aa61752708c4e7cf",
"assets/assets/fonts/Nunito_500Medium.ttf": "04058d9f3583d30ece037e060c5b9721",
"assets/assets/fonts/Nunito_700Bold.ttf": "c133c0b8cd169e7798d0cd239477cf32",
"assets/assets/fonts/CormorantGaramond_600SemiBold.ttf": "a772acca0082468aeed7caffa29bd04c",
"assets/assets/fonts/Nunito_800ExtraBold.ttf": "2b1bb82750274fc2d1043bf3891cb531",
"assets/assets/fonts/Nunito_600SemiBold.ttf": "b1364260246b29fd9393a1a071f3af61",
"assets/assets/fonts/PatrickHand_400Regular.ttf": "0b94e62171b862ddb28135554050f315",
"assets/assets/fonts/Nunito_900Black.ttf": "3ffae19d12dc67269f5cdd8d7a0aaeaf",
"assets/assets/fonts/CormorantGaramond_600SemiBold_Italic.ttf": "ef275f3122ce4574dadd5b7d04b5a41f",
"assets/assets/micky/m20.jpg": "b3d8ff201b2469b6342925aa83cbec34",
"assets/assets/micky/m34.jpg": "65a7113a715b6252f95fce9f7f3767c3",
"assets/assets/micky/m02.jpg": "da7c7db02a4aef7f536f9a616081d7d0",
"assets/assets/micky/m06.jpg": "d1e7760459fa720468d62d30622b40c2",
"assets/assets/micky/m24.jpg": "2919f5b36b88f8f2c2b836f382ddf0af",
"assets/assets/micky/m19.jpg": "96bc71b1f682a73229bafdc0f3b722dd",
"assets/assets/micky/m21.jpg": "e047bf57f040fc53ab847634a4abb2e8",
"assets/assets/micky/m17.jpg": "3d1e8199425d8bdcfb832f565a932527",
"assets/assets/micky/m01.jpg": "0b1159d444964a42f036859a81c5a5c2",
"assets/assets/micky/m37.jpg": "398d6152f4be329b7bee4a22e3a6052a",
"assets/assets/micky/m15.jpg": "11361cebeb3c91e7a9d711e44d6b460e",
"assets/assets/micky/m07.jpg": "cb29ee298ca98db7a7cc87e2a034176b",
"assets/assets/micky/m31.jpg": "727d1607e460e8ec2775e6e1da774eb0",
"assets/assets/micky/m16.jpg": "38090fcd3ee8cc307915dfa83d45c29c",
"assets/assets/micky/m27.jpg": "29afc6a7984a7cfab2fd4822bf08c9ed",
"assets/assets/micky/m35.jpg": "02e12ef72e038325a944f7adffd0b09d",
"assets/assets/micky/m14.jpg": "9ca086170410ebbf9c1d2de9e6feec19",
"assets/assets/micky/m10.jpg": "8ea6c76e98fdfd202a4900d756d0b99b",
"assets/assets/micky/m05.jpg": "4e9fc9a9e0b7a5cc9f8ef8149205fb22",
"assets/assets/micky/m23.jpg": "3d7f69739660156ddd6fbaeb99c62aa7",
"assets/assets/micky/m29.jpg": "3f0d7549402a02b957ee6c9d6f45a59d",
"assets/assets/micky/m04.jpg": "0d9482f6509677f82ff56b0e5ad1196d",
"assets/assets/micky/m36.jpg": "bb843a7b73c9bd6e6cd2a42db89310e1",
"assets/assets/micky/m33.jpg": "2002a38f1e7ae1c5eb237bf782ad88ae",
"assets/assets/micky/m38.jpg": "149a92764304a0360e990ed7134f2c8d",
"assets/assets/micky/m25.jpg": "100468a4f6a8ee6ac3f5f72bf2994389",
"assets/assets/micky/m30.jpg": "434b84faefa9d1f823fe79590b808c68",
"assets/assets/micky/m32.jpg": "32417627380357016af87bf663ec5498",
"assets/assets/micky/m28.jpg": "7bda5a733e45a2fc58a0dc2b76db5a72",
"assets/assets/micky/m12.jpg": "13e410a784ea1947b7f390165c2f0af9",
"assets/assets/micky/m11.jpg": "d81f10c5cd0e368e85f09b4a869dbccc",
"assets/assets/micky/m09.jpg": "300c6704bd52bde9d43ff009768bf281",
"assets/assets/micky/m03.jpg": "0c44bbe76f020e80a70a1c1afac455e3",
"assets/assets/micky/m08.jpg": "0d00494be05671a9039e4a80e32866aa",
"assets/assets/micky/m22.jpg": "f009108907dda951ad49f8096691dd85",
"assets/assets/micky/m13.jpg": "ad0c507504a1aa4ee30490c255b64a59",
"assets/assets/micky/m18.jpg": "cafb3386ad5944c35f9de197c1cdece1",
"assets/assets/micky/m26.jpg": "473aea24eb07d8e3bdfc082cf8ef5e30",
"assets/assets/tissus/tulle.webp": "d2956964d5a27554c6ce7bc85f63b05b",
"assets/assets/tissus/coton.webp": "0f9c7d5c8aafd485adc439ff3f3db704",
"assets/assets/tissus/velours.webp": "068c6eefe318a35c59c28e2bfb01a87f",
"assets/assets/tissus/mousseline.webp": "8425c0878b71410f67e910b936feef8f",
"assets/assets/tissus/soie.webp": "48641180af59dcda760d82e20e5062a2",
"assets/assets/tissus/feutrine.webp": "b453709bd3f10bfcc801f0939f823f18",
"assets/assets/tissus/m_chevrons.webp": "0601982961851308b859e55e27adf8ef",
"assets/assets/tissus/m_ecailles.webp": "2a1ff96ff9b4a286542fa3a419dd6003",
"assets/assets/tissus/denim.webp": "1cc0f4e3ffb2d3e57deba3491e8b8f25",
"assets/assets/tissus/m_mariniere.webp": "e095d2f6680ce5fcae5d795c73ebdc67",
"assets/assets/tissus/m_vagues.webp": "b39eab0ab2dce42fe6469ca36452a0e7",
"assets/assets/tissus/m_liberty.webp": "a6576abf17840c52d9ab63077670b8ed",
"assets/assets/tissus/m_fines.webp": "85e950ea68d73f3a22d496c0f76269ae",
"assets/assets/tissus/m_feuilles.webp": "c098a6e11b88057318600bbc48d998b4",
"assets/assets/tissus/m_tartan.webp": "5394b82af0a4ac794c7ba8aa45fa4596",
"assets/assets/tissus/satin.webp": "02771939224df952a2a63e60483d8532",
"assets/assets/tissus/m_damier.webp": "4a21953d52a9b108295c93fb5ba0c858",
"assets/assets/tissus/m_carreaux.webp": "9ea7786bfb592ea5071494ed337d5cae",
"assets/assets/tissus/fourrure.webp": "79e7aa8319274caaf5a9f22ea822ae05",
"assets/assets/tissus/m_pois.webp": "eb05c4a127ad12b911a394e3ac487e4d",
"assets/assets/tissus/maille.webp": "d094c2b00455942567fb3e82d48980ae",
"assets/assets/tissus/m_fleurs.webp": "a7c6ccca52ad54f8de93cef2e8413b45",
"assets/assets/tissus/m_coeurs.webp": "0560ef19a1e67985018ce5fb54ee5586",
"assets/assets/tissus/m_leopard.webp": "62e5bea2cfac780396c7c914cc7a462c",
"assets/assets/tissus/m_plumetis.webp": "093026a75d1096ee774b67fba8ad13d7",
"assets/assets/tissus/bouclette.webp": "597103fe437f13f5f4832e3068eafa5d",
"assets/assets/tissus/cotele.webp": "909a4f6d6837a90ab0cb3e7874cd541f",
"assets/assets/tissus/m_vichy.webp": "86dcc66948e3fb610c354d8af7f1c0ae",
"assets/assets/tissus/matelasse.webp": "dda67ede9488c4df10a89fd139a5e292",
"assets/assets/tissus/cuir.webp": "4256a26a30b8477bd3e48d7c32e5c5be",
"assets/assets/tissus/m_rayures.webp": "ef842469032df7fedc82ed970945be9f",
"assets/assets/tissus/m_pdp.webp": "5775f5ec45c4c3f9bd7986eb87a5d7c3",
"assets/assets/tissus/m_etoiles.webp": "df863cc9954c9f20781268479cea9de3",
"assets/assets/tissus/lin.webp": "cce1ab2815cdd416b6a12cae8b7bed10",
"assets/assets/tissus/dentelle.webp": "3c567b3bc4af5807419453d81a9479ec",
"assets/shaders/ink_sparkle.frag": "ecc85a2e95f5e9f53123dcaf8cb9b6ce",
"assets/FontManifest.json": "3e0ddfdf12b573c15bba8155a26e2a1f",
"assets/AssetManifest.json": "0f300ceeea199ac4bc12056331313e38",
"icons/Icon-192.png": "ac9a721a12bbc803b44f645561ecb1e1",
"icons/Icon-512.png": "96e752610906ba2a93c65f8abe1645f1",
"icons/Icon-maskable-512.png": "301a7604d45b3e739efc881eb04896ea",
"icons/Icon-maskable-192.png": "c457ef57daa1d16f64b27b786ec2ea3c",
"canvaskit/skwasm.js": "ea559890a088fe28b4ddf70e17e60052",
"canvaskit/chromium/canvaskit.js": "8191e843020c832c9cf8852a4b909d4c",
"canvaskit/chromium/canvaskit.js.symbols": "b61b5f4673c9698029fa0a746a9ad581",
"canvaskit/chromium/canvaskit.wasm": "f504de372e31c8031018a9ec0a9ef5f0",
"canvaskit/canvaskit.js": "728b2d477d9b8c14593d4f9b82b484f3",
"canvaskit/skwasm.js.symbols": "e72c79950c8a8483d826a7f0560573a1",
"canvaskit/canvaskit.js.symbols": "bdcd3835edf8586b6d6edfce8749fb77",
"canvaskit/skwasm.wasm": "39dd80367a4e71582d234948adc521c0",
"canvaskit/canvaskit.wasm": "7a3f4ae7d65fc1de6a6e7ddd3224bc93",
"favicon.png": "5dcef449791fa27946b3d35ad8803796",
"flutter_bootstrap.js": "a5c080fd91fc99edca79d829eea10978",
"main.dart.js": "27061afadb469c1a3cb712fc10c02076"};
// The application shell files that are downloaded before a service worker can
// start.
const CORE = ["main.dart.js",
"index.html",
"flutter_bootstrap.js",
"assets/AssetManifest.bin.json",
"assets/FontManifest.json"];

// During install, the TEMP cache is populated with the application shell files.
self.addEventListener("install", (event) => {
  self.skipWaiting();
  return event.waitUntil(
    caches.open(TEMP).then((cache) => {
      return cache.addAll(
        CORE.map((value) => new Request(value, {'cache': 'reload'})));
    })
  );
});
// During activate, the cache is populated with the temp files downloaded in
// install. If this service worker is upgrading from one with a saved
// MANIFEST, then use this to retain unchanged resource files.
self.addEventListener("activate", function(event) {
  return event.waitUntil(async function() {
    try {
      var contentCache = await caches.open(CACHE_NAME);
      var tempCache = await caches.open(TEMP);
      var manifestCache = await caches.open(MANIFEST);
      var manifest = await manifestCache.match('manifest');
      // When there is no prior manifest, clear the entire cache.
      if (!manifest) {
        await caches.delete(CACHE_NAME);
        contentCache = await caches.open(CACHE_NAME);
        for (var request of await tempCache.keys()) {
          var response = await tempCache.match(request);
          await contentCache.put(request, response);
        }
        await caches.delete(TEMP);
        // Save the manifest to make future upgrades efficient.
        await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
        // Claim client to enable caching on first launch
        self.clients.claim();
        return;
      }
      var oldManifest = await manifest.json();
      var origin = self.location.origin;
      for (var request of await contentCache.keys()) {
        var key = request.url.substring(origin.length + 1);
        if (key == "") {
          key = "/";
        }
        // If a resource from the old manifest is not in the new cache, or if
        // the MD5 sum has changed, delete it. Otherwise the resource is left
        // in the cache and can be reused by the new service worker.
        if (!RESOURCES[key] || RESOURCES[key] != oldManifest[key]) {
          await contentCache.delete(request);
        }
      }
      // Populate the cache with the app shell TEMP files, potentially overwriting
      // cache files preserved above.
      for (var request of await tempCache.keys()) {
        var response = await tempCache.match(request);
        await contentCache.put(request, response);
      }
      await caches.delete(TEMP);
      // Save the manifest to make future upgrades efficient.
      await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
      // Claim client to enable caching on first launch
      self.clients.claim();
      return;
    } catch (err) {
      // On an unhandled exception the state of the cache cannot be guaranteed.
      console.error('Failed to upgrade service worker: ' + err);
      await caches.delete(CACHE_NAME);
      await caches.delete(TEMP);
      await caches.delete(MANIFEST);
    }
  }());
});
// The fetch handler redirects requests for RESOURCE files to the service
// worker cache.
self.addEventListener("fetch", (event) => {
  if (event.request.method !== 'GET') {
    return;
  }
  var origin = self.location.origin;
  var key = event.request.url.substring(origin.length + 1);
  // Redirect URLs to the index.html
  if (key.indexOf('?v=') != -1) {
    key = key.split('?v=')[0];
  }
  if (event.request.url == origin || event.request.url.startsWith(origin + '/#') || key == '') {
    key = '/';
  }
  // If the URL is not the RESOURCE list then return to signal that the
  // browser should take over.
  if (!RESOURCES[key]) {
    return;
  }
  // If the URL is the index.html, perform an online-first request.
  if (key == '/') {
    return onlineFirst(event);
  }
  event.respondWith(caches.open(CACHE_NAME)
    .then((cache) =>  {
      return cache.match(event.request).then((response) => {
        // Either respond with the cached resource, or perform a fetch and
        // lazily populate the cache only if the resource was successfully fetched.
        return response || fetch(event.request).then((response) => {
          if (response && Boolean(response.ok)) {
            cache.put(event.request, response.clone());
          }
          return response;
        });
      })
    })
  );
});
self.addEventListener('message', (event) => {
  // SkipWaiting can be used to immediately activate a waiting service worker.
  // This will also require a page refresh triggered by the main worker.
  if (event.data === 'skipWaiting') {
    self.skipWaiting();
    return;
  }
  if (event.data === 'downloadOffline') {
    downloadOffline();
    return;
  }
});
// Download offline will check the RESOURCES for all files not in the cache
// and populate them.
async function downloadOffline() {
  var resources = [];
  var contentCache = await caches.open(CACHE_NAME);
  var currentContent = {};
  for (var request of await contentCache.keys()) {
    var key = request.url.substring(origin.length + 1);
    if (key == "") {
      key = "/";
    }
    currentContent[key] = true;
  }
  for (var resourceKey of Object.keys(RESOURCES)) {
    if (!currentContent[resourceKey]) {
      resources.push(resourceKey);
    }
  }
  return contentCache.addAll(resources);
}
// Attempt to download the resource online before falling back to
// the offline cache.
function onlineFirst(event) {
  return event.respondWith(
    fetch(event.request).then((response) => {
      return caches.open(CACHE_NAME).then((cache) => {
        cache.put(event.request, response.clone());
        return response;
      });
    }).catch((error) => {
      return caches.open(CACHE_NAME).then((cache) => {
        return cache.match(event.request).then((response) => {
          if (response != null) {
            return response;
          }
          throw error;
        });
      });
    })
  );
}
