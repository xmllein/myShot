cask "myshot" do
  arch arm: "arm64", intel: "universal"

  version "1.0.7"
  sha256 arm:   "7e9ec988731ac087a0ed137fa897c804d64ec0068a65198ae092afdd99bc6ba0",
         intel: "560bed96bf221173b55f4ea5913d0cb32be9d1a81c71b2e2be530e0358cc2027"

  url "https://github.com/xmllein/myShot/releases/download/v#{version}/myShot-v#{version}-macos-#{arch}.dmg"
  name "myShot"
  desc "Fast, lightweight, local-first macOS screenshot, annotation, pin, OCR, and recording suite"
  homepage "https://github.com/xmllein/myShot"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"

  app "myShot.app"

  zap trash: [
    "~/Library/Application Support/io.myshot.myShot",
    "~/Library/Preferences/io.myshot.app.plist",
  ]
end
