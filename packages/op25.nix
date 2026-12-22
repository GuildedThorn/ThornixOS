{
  lib,
  stdenv,
  fetchFromGitHub,
  cmake,
  pkg-config,
  makeWrapper,
  python3,
  gnuradio,
  boost,
  cppunit,
  spdlog,
  libsndfile,
  mpir,
  gmp,
  volk,
  orc,
  gnuplot,
}:

let
  # Runtime Python dependencies of the receiver scripts.
  appPythonPath = lib.makeSearchPath python3.sitePackages [
    python3.pkgs.numpy
    python3.pkgs.requests
    python3.pkgs.waitress
    python3.pkgs.packaging
    gnuradio.pkgs.osmosdr
  ];
in

stdenv.mkDerivation {
  pname = "op25";
  version = "unstable-2026-12-13";

  # `gr310` is the branch that tracks GNU Radio 3.10, which is what the locked
  # nixpkgs ships. No upstream tarball exists, so pin the branch commit.
  src = fetchFromGitHub {
    owner = "boatbod";
    repo = "op25";
    rev = "318bae5181262c9c955b9d16554d157caa62b8d7";
    hash = "sha256-UeIYCCDZTDdBEbi5dV/j1DPqcipvO4NbBZl2elBkl/M=";
  };

  nativeBuildInputs = [
    cmake
    pkg-config
    makeWrapper
    python3
  ];

  buildInputs = [
    gnuradio.unwrapped
    python3
    python3.pkgs.numpy
    python3.pkgs.pybind11
    boost
    cppunit
    spdlog
    libsndfile
    # Not linked by op25 itself, but GNU Radio's exported CMake package and its
    # public headers (block.h pulls in gmpxx.h) require them at configure and
    # compile time.
    mpir
    gmp
    volk
    orc
  ];

  # op25 declares `cmake_minimum_required(2.6)`, which CMake 4 rejects unless a
  # floor is supplied.
  env.CMAKE_POLICY_VERSION_MINIMUM = "3.5";

  # CMake 4 no longer allows CMP0026/CMP0045 to be set to OLD at all. Upstream's
  # own field-test/deploy.sh rewrites these same two lines to NEW.
  postPatch = ''
    substituteInPlace CMakeLists.txt \
      --replace-fail 'cmake_policy(SET CMP0026 OLD)' 'cmake_policy(SET CMP0026 NEW)' \
      --replace-fail 'cmake_policy(SET CMP0045 OLD)' 'cmake_policy(SET CMP0045 NEW)'
  '';

  cmakeFlags = [
    "-DENABLE_PYTHON=ON"
    # Upstream tests the uppercase spelling, but CMake sets `CppUnit_FOUND`.
    "-DCPPUNIT_FOUND=TRUE"
    "-DPYTHON_EXECUTABLE=${python3}/bin/python3"
    "-DPYTHON3_EXECUTABLE=${python3}/bin/python3"
  ];

  # The build installs only the GNU Radio blocks and bindings; upstream's
  # apps/CMakeLists.txt is effectively empty, so rx.py and its supporting
  # modules are never installed. They are a flat set of importable modules with
  # a few helpers in tdma/ and tx/, so ship the tree intact and put every
  # directory that contains an importable module on PYTHONPATH.
  postInstall = ''
    appsDir="$out/share/op25/apps"
    mkdir -p "$appsDir"
    cp -a "$src/op25/gr-op25_repeater/apps/." "$appsDir"/
    chmod -R u+w "$appsDir"
    rm -f "$appsDir/CMakeLists.txt"

    # The `-l http:host:port` terminal serves static files from a path relative
    # to the working directory, which only resolves when the receiver runs from
    # the source's apps directory. Point it at the installed copy instead.
    cp -a "$src/op25/gr-op25_repeater/www" "$out/share/op25/www"
    chmod -R u+w "$out/share/op25/www"
    substituteInPlace "$appsDir/http_server.py" \
      --replace-fail "'../www/www-static'" "'$out/share/op25/www/www-static'" \
      --replace-fail "'../www/images'" "'$out/share/op25/www/images'"

    pyPath="$appsDir:$appsDir/tdma:$appsDir/tx:$out/${python3.sitePackages}:${gnuradio.unwrapped}/${python3.sitePackages}:${appPythonPath}"

    for app in rx.py multi_rx.py; do
      makeWrapper ${python3}/bin/python3 "$out/bin/$app" \
        --add-flags "$appsDir/$app" \
        --prefix PYTHONPATH : "$pyPath" \
        --prefix PATH : "${gnuplot}/bin"
    done
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    # -h parses options and imports every decoder module before touching a
    # device, which catches missing Python dependencies without hardware.
    $out/bin/rx.py -h > /dev/null
    $out/bin/multi_rx.py -h > /dev/null
    runHook postInstallCheck
  '';

  meta = {
    description = "P25 Phase 1/2 and DMR trunking receiver for GNU Radio";
    longDescription = ''
      The boatbod fork of OP25. Provides a P25 conventional, Phase 1 and Phase 2
      trunking receiver (rx.py) and a multi-channel receiver (multi_rx.py) built
      on GNU Radio, with FM, DMR and P25 demodulation and optional SDR support
      through gr-osmosdr.
    '';
    homepage = "https://github.com/boatbod/op25";
    license = lib.licenses.gpl3Plus;
    mainProgram = "rx.py";
    platforms = lib.platforms.linux;
  };
}
