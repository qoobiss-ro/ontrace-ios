# Introduction 

Ontrace SDK provides a set of screens and functionalities that enable applications to implement a user identity verification flow for Romanian identity cards. It comes with a predefined set of steps to guide the user through validating his identity.

## Installation

Our sales team provides a **client id** and **client secret**. Pass both into `IdentificationFlow.startFlowNative`. Do not commit them. An API key is not accepted on the token call. 

### Swift Package Manager

The published version is the git tag `0.1.1`. The release branch `releases/release-0.1.1` is not the package version.

In Xcode, choose File → Add Package Dependencies and enter:

`https://github.com/qoobiss-ro/ontrace-ios.git`

Select the `OntraceSDK` product. Or add this to your `Package.swift`:

```swift
.package(url: "https://github.com/qoobiss-ro/ontrace-ios.git", from: "0.1.1")
```

Then depend on the `OntraceSDK` product and `import OntraceSDK`.
   
## Requirements

iOS 15.6+
Swift 5.10+
Xcode 16+

## Project setup

Here's a quick example to get started with `OntraceSDK`:

### Add Camera Permission key in the plist file

Here’s a step-by-step breakdown:
1.	In Xcode, open the Info.plist file of your app.
2.	Right-click and choose Add Row.
3.	From the dropdown menu, select NSCameraUsageDescription.
4.	In the Value column, type a description of why you need camera access (e.g., “This app requires access to the camera to take photos and scan documents.”).

<key>NSCameraUsageDescription</key>
<string>This app requires access to the camera for scanning documents.</string> 

### NFC setup (optional, for identity document chip reading)

To support reading identity document chips via NFC (e.g. Romanian eID), configure the following.

**1. NFC usage description (Info.plist)**

Add a usage description so the system can show a prompt when starting an NFC session:

```xml
<key>NFCReaderUsageDescription</key>
<string>We need to scan your ID document chip to verify your identity.</string>
```

**2. NFC capability in Xcode**

1. Open your project in Xcode and select your app target.
2. Go to **Signing & Capabilities**.
3. Click **+ Capability** and add **Near Field Communication Tag Reading**.
4. Xcode will add the required entries to your entitlements file.

**3. ISO7816 select identifiers (for eID / passport reading)**

Reading identity document chips requires the ISO7816 entitlement with the application identifiers (AIDs) used by the chip. Add this to your **entitlements file** (e.g. `YourApp.entitlements`), **only if your App ID has this capability enabled** by Apple:

```xml
<key>com.apple.developer.nfc.readersession.iso7816.select-identifiers</key>
<array>
    <string>A0000002471001</string>
    <string>A0000002472001</string>
    <string>00000000000000</string>
    <string>A000000077030C60000000FE00000500</string>
</array>
```

- If you see *"com.apple.developer.nfc.readersession.iso7816.select-identifiers not found and could not be included in profile"*, your current App ID does not have this entitlement. Remove the key and array above from the entitlements file to fix signing. NFC chip reading will not work until Apple enables the ISO7816 / identity document capability for your App ID (contact your Apple account representative or follow your partner program instructions).
- NFC chip reading works only on **physical devices** with NFC; it is not available in the simulator.

### Code Example 

```swift
import SwiftUI
import OntraceSDK

struct ContentView: View {
    var body: some View {
        VStack {
            AnyView(IdentificationFlow.startFlowNative(
                clientId: "CLIENT_ID",
                clientSecret: "CLIENT_SECRET",
                onMessage: { message in
                    print("message is \(message)") },
                onCompleteResult: { result in
                    print("result is \(result)")
                    print("requestId is \(result.requestId)")
                })
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
        }
    }
}
```

### Running on devices and simulators

The SDK is made to build together with the client app for both physical devices and simulators but the user is able to complete the flow only on a real device due to hardware limitations for camera usage. NFC chip reading (when configured) also requires a physical device with NFC; it is not available in the simulator. 
### Results

The `onMessage` callback is called on each flow state transition.

`onCompleteResult` is called when the flow ends, with an `OntraceCompletionResult`:

- `requestId` is the order id for this session. Use it as `orderId` on the token and result calls.
- `identificationResult` is `success`, `failure`, or `cancel`.

The user can cancel on the landing page or on Terms and Conditions, or they can finish the full flow.

`onCompleteResult` does not include the verification verdict. Load it with the same client id and client secret, using `requestId` as `orderId`. The production base URL is `https://eu-api.ontrace.online/api/v2/`. The example `ResultRepository` calls that host.

**1. Mint a client token**

`POST {baseUrl}token/client`

```bash
curl --location 'https://eu-api.ontrace.online/api/v2/token/client' \
--header 'Content-Type: application/json' \
--data '{
    "clientId": "YOUR_CLIENT_ID",
    "clientSecret": "YOUR_CLIENT_SECRET",
    "orderId": "YOUR_ORDER_ID"
}'
```

The response contains `access_token`. An API key is not accepted on this call.

**2. Fetch the result**

`GET {baseUrl}validation/identity/result?orderId={requestId}`

```bash
curl --location 'https://eu-api.ontrace.online/api/v2/validation/identity/result?orderId=YOUR_ORDER_ID' \
--header 'Authorization: Bearer YOUR_ACCESS_TOKEN'
```

Poll about every 2 seconds while `order.status` is `Running` or `NotStarted`. Stop when it is `Processed` or `Incomplete`. The example does this in `ResultViewModel`.

The body is report v2.1. It is either JSON, when the payload starts with `{`, or Base64 of an AES-CBC ciphertext. Keys may be camelCase or PascalCase.

Use these fields:

- `order.status` — processing state
- `outcome.overall` and `outcome.document` — the verdict
- `checks`, `subject`, `document`, `risk`, and `artifacts` — details and capture snapshots (`idFront`, `idBack`, `selfie`, `documentPortrait`)

### Decrypting the result

When the body is Base64 ciphertext, read it as text, then:

1. Base64-decode the body.
2. The first 16 bytes are the IV. The rest is the ciphertext.
3. The key is the decryption key string as UTF-8 bytes. It must be exactly 32 bytes (AES-256). There is no hash or key derivation.
4. Decrypt with AES-256-CBC and remove the PKCS#7 padding.
5. The plaintext is UTF-8 JSON (`ValidationResponse`). It may start with a byte-order mark; take the object from the first `{`.

Decrypt it with `DecryptResponseUseCase`, then take the JSON object out of the plaintext:

```swift
let decrypted = DecryptResponseUseCase().call(inputText: responseBody)
let json = decrypted?.extractJSONPart()
```
