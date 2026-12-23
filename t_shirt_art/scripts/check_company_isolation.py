from pathlib import Path
import json
import re
import sys

APP_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = APP_ROOT.parent
violations = []

for source in (APP_ROOT / "lib").rglob("*.dart"):
    text = source.read_text(encoding="utf-8")
    if source.name != "company_firebase.dart" and re.search(r"FirebaseFirestore\.instance\b", text):
        violations.append(f"{source.relative_to(REPO_ROOT)} uses the default Firestore instance")
    if "REPLACE_WITH_T_SHIRT_ART_WORKER_URL" in text:
        violations.append(f"{source.relative_to(REPO_ROOT)} still has a Worker URL placeholder")
    if "FigHubImagePicker" in text or "fighub_image_picker.dart" in text:
        violations.append(f"{source.relative_to(REPO_ROOT)} still references the old FigHub image picker")
    if "FigHubInterests" in text:
        violations.append(f"{source.relative_to(REPO_ROOT)} still references the old FigHub interests helper")

company_firebase = (APP_ROOT / "lib/company_firebase.dart").read_text(encoding="utf-8")
if "databaseId = '(default)'" not in company_firebase or "collectionPrefix = 'tshirt_art_'" not in company_firebase:
    violations.append("T-Shirt Art must use the default DB with a dedicated top-level collection prefix")

cloudinary = (APP_ROOT / "lib/cloudinary_service.dart").read_text(encoding="utf-8")
for expected in ("jcfyuify", "appId': 't_shirt_art'", "fighub.youssef-khaled-badawy.workers.dev"):
    if expected not in cloudinary:
        violations.append(f"Cloudinary integration is missing expected shared-service setting: {expected}")

rules = (REPO_ROOT / "fighub/firestore.rules").read_text(encoding="utf-8")
tshirt_rules = rules.split("// T-Shirt Art isolated collections", 1)[-1]
tshirt_rules_compact = re.sub(r"\s+", " ", tshirt_rules)
if "officialCatalog" not in tshirt_rules or ".data.get('role', 'user') != 'admin'" not in tshirt_rules:
    violations.append("Design requests must be customer-only and target the app's official admin catalog")
if "request.resource.data.imageUrl.size() > 0" in tshirt_rules:
    violations.append("Design request reference images must remain optional")

# New printing conversations may only be opened by a registered buyer and
# must target the single official admin store account.
chat_rules = tshirt_rules.split("match /tshirt_art_chats/{chatId}", 1)[-1].split("match /", 1)[0]
chat_rules_compact = re.sub(r"\s+", " ", chat_rules)
for expected in (
    "request.auth.uid == request.resource.data.buyerId",
    "request.resource.data.chatType == 'printing'",
    "request.resource.data.participants.size() == 2",
    ".data.get('role', 'user') == 'user'",
    ".data.role == 'admin'",
    ".data.officialCatalog == true",
    ".data.role == 'admin'",
):
    if expected not in chat_rules_compact:
        violations.append(f"Printing chat creation must enforce buyer-to-official-admin-only access: {expected}")

# First checkout writes the order, reservation, event, chat, and chat-order
# projection atomically. New parent documents must be validated with getAfter.
reservation_rules = tshirt_rules.split("match /tshirt_art_products/{productId}/reservations/{buyerId}", 1)[-1].split("match /tshirt_art_chats/{chatId}/orders", 1)[0]
reservation_compact = re.sub(r"\s+", " ", reservation_rules)
if "orderProductAfter()" not in reservation_rules or "getAfter(/databases/$(database)/documents/tshirt_art_products/$(productId))" not in reservation_compact:
    violations.append("Print order reservation must validate its newly-created parent order with getAfter")
if "reservationAfter()" not in reservation_rules or "getAfter(/databases/$(database)/documents/tshirt_art_products/$(productId)/reservations/$(buyerId))" not in reservation_compact:
    violations.append("Print order event must validate its newly-created reservation with getAfter")
chat_order_rules = tshirt_rules.split("match /tshirt_art_chats/{chatId}/orders/{orderId}", 1)[-1]
if "chatAfter()" not in chat_order_rules or "getAfter(/databases/$(database)/documents/tshirt_art_chats/$(chatId))" not in re.sub(r"\s+", " ", chat_order_rules):
    violations.append("First print order must validate a chat created in the same transaction")

chat_order_rules = tshirt_rules.split("match /tshirt_art_chats/{chatId}/orders/{orderId}", 1)[-1].split("match /tshirt_art_chats/{chatId}/sales/{saleId}", 1)[0]
chat_order_compact = re.sub(r"\\s+", " ", chat_order_rules)
for expected in (
    "orderAfter().productType == 'print_order'",
    "reservationAfter().status == 'Active'",
    "existsAfter(/databases/$(database)/documents/tshirt_art_products/$(request.resource.data.productId))",
):
    if expected not in chat_order_compact:
        violations.append(f"Chat order projections must be backed by a real reserved order: {expected}")

sale_rules = tshirt_rules.split("match /tshirt_art_chats/{chatId}/sales/{saleId}", 1)[-1].split("match /", 1)[0]
sale_compact = re.sub(r"\\s+", " ", sale_rules)
for expected in (
    "request.auth.uid == chat().sellerId",
    "orderAfter().status == 'Sold'",
    "reservationAfter().status == 'Settled'",
    "chatOrderAfter().status == 'Settled'",
    "allow update, delete: if false;",
):
    if expected not in sale_compact:
        violations.append(f"Sales must be seller-created from a real settled order: {expected}")

message_rules = rules.split("match /tshirt_art_chats/{chatId}/messages/{messageId}", 1)[-1].split("match /", 1)[0]
message_compact = re.sub(r"\s+", " ", message_rules)
if "tshirt_art_chats/$(chatId)" not in message_compact or "request.resource.data.senderId == request.auth.uid" not in message_compact:
    violations.append("T-Shirt Art messages must use scoped chat membership rules")

chat_page = (APP_ROOT / "lib/chat_page.dart").read_text(encoding="utf-8")
chat_service = (APP_ROOT / "lib/chat_service.dart").read_text(encoding="utf-8")
chat_list = (APP_ROOT / "lib/chat_list_page.dart").read_text(encoding="utf-8")
if "Icons.done_all" in chat_page or "Icons.done" in chat_page or "markMessagesRead(" in chat_page or "markMessagesDelivered(" in chat_service or "markMessagesRead(" in chat_service or "markChatAsRead(" in chat_service or "markMessagesDelivered(" in chat_list or "_watchDeliveryReceipts" in chat_list or "lastReadBy" in chat_rules:
    violations.append("T-Shirt Art chat must not display or write sent/delivered/read checkmarks")

products_rules = tshirt_rules.split("match /tshirt_art_print_products/{printProductId}", 1)[-1].split("match /", 1)[0]
products_rules_compact = re.sub(r"\s+", " ", products_rules)
if ".data.role == 'admin'" not in products_rules_compact or "request.resource.data.get('catalogManaged', false) == true" not in products_rules_compact:
    violations.append("Only the official admin may create managed catalog products")

# A customer cannot create or promote an admin account, and cannot mark a
# public seller profile as an admin. Only the project owner changes user roles.
user_rules = tshirt_rules.split("match /tshirt_art_users/{userId}", 1)[-1].split("match /", 1)[0]
if "request.resource.data.role == 'user'" not in user_rules or ".affectedKeys()" not in user_rules or ".hasAny(['role'])" not in user_rules:
    violations.append("T-Shirt Art users must not be able to self-assign or change admin roles")
seller_profile_rules = tshirt_rules.split("match /tshirt_art_seller_profiles/{sellerId}", 1)[-1].split("match /", 1)[0]
if "!request.resource.data.diff(resource.data).affectedKeys().hasAny([" not in re.sub(r"\s+", "", seller_profile_rules):
    violations.append("Seller profiles must not allow self-assignment of admin/verification flags")

business_rules = tshirt_rules.split("match /tshirt_art_print_businesses/{businessId}", 1)[-1].split("match /", 1)[0]
business_compact = re.sub(r"\s+", " ", business_rules)
if business_compact.count("request.resource.data.officialCatalog == true") < 2 or business_compact.count(".data.role == 'admin'") < 2:
    violations.append("Only the admin may create/update the single official T-Shirt Art store")
if ".data.officialCatalog == true" not in products_rules_compact:
    violations.append("Catalog products must belong to the official store, not a customer-created business")

# Nested Firestore match permissions are ORed with top-level matches. Keep
# exactly one strict message rule; a permissive nested rule would override
# the explicit top-level denial of delivery/read receipts.
chat_document_rules = tshirt_rules.split("match /tshirt_art_chats/{chatId}", 1)[-1].split("// T-Shirt Art print-order ledgers", 1)[0]
if "match /messages/{messageId}" in chat_document_rules or "deliveredAt" in chat_document_rules or "readAt" in chat_document_rules:
    violations.append("Chat rules must not contain nested duplicate message permissions or delivery/read receipts")
if "allow update: if false;" not in message_rules or "request.resource.data.createdAt == request.time" not in message_compact:
    violations.append("Messages must use the strict single-path participant-only create rule with no updates")

# T-Shirt Art order documents contain private buyer details. They are
# readable only by the buyer and the single official seller.
order_parent_rules = tshirt_rules.split("match /tshirt_art_products/{productId}", 1)[-1].split("match /", 1)[0]
order_parent_compact = re.sub(r"\s+", " ", order_parent_rules)
if "resource.data.buyerId == request.auth.uid" not in order_parent_compact or "resource.data.sellerId == request.auth.uid" not in order_parent_compact:
    violations.append("Private print orders must be readable only by their buyer and seller")
if "allow read: if request.auth != null;" in order_parent_rules:
    violations.append("Private print orders must not be globally readable by all signed-in users")

# Print stock can only decrease atomically with creation of the matching order.
for expected in (
    "request.resource.data.lastOrderId is string",
    "existsAfter(",
    ".data.productType == 'print_order'",
    ".data.sourcePrintProductId == printProductId",
    ".data.buyerId == request.auth.uid",
    ".data.sellerId == resource.data.sellerId",
    "hasOnly(['stockQuantity', 'lastOrderId', 'updatedAt'])",
):
    if re.sub(r"\s+", " ", expected) not in tshirt_rules_compact:
        violations.append(f"Print stock decrement is not bound to its matching order: {expected}")
for collection in ("products", "app_config", "users", "seller_profiles", "seller_reviews", "offers", "verification_requests", "print_businesses", "print_products", "print_design_requests", "chats"):
    if f"match /tshirt_art_{collection}/" not in tshirt_rules:
        violations.append(f"Missing namespaced Firestore rules for {collection}")

print_page = (APP_ROOT / "lib/print_marketplace_page.dart").read_text(encoding="utf-8")
if print_page.count("if (widget.isAdminCatalog && _isOwner)") < 2 or "if (!widget.isAdminCatalog || !_isOwner || _busy) return;" not in print_page:
    violations.append("Catalog management controls and add-product actions must be restricted to verified admin mode")

worker = (REPO_ROOT / "fighub/backend/worker.js").read_text(encoding="utf-8")
for expected in ("tshirt_art_", "t_shirt_art", "ONESIGNAL_TSHIRT_ART_APP_ID", "ONESIGNAL_TSHIRT_ART_REST_API_KEY", "firestoreCollectionName"):
    if expected not in worker:
        violations.append(f"Shared Worker is missing app-scoped routing: {expected}")

# Catalog uploads must be authorized by the T-Shirt Art database role,
# and app uploads must be written into disjoint Cloudinary namespaces.
for expected in (
    "purpose === 'catalog'",
    "Administrator role required for catalog uploads",
    "readFirestoreDocument(",
    "'(default)'",
    "t_shirt_art/catalog",
    "t_shirt_art/uploads",
):
    if expected not in worker:
        violations.append(f"Shared Worker catalog isolation is missing: {expected}")

firebase_config = json.loads((APP_ROOT / "firebase.json").read_text(encoding="utf-8"))
if firebase_config.get("firestore", {}).get("database") != "(default)" or firebase_config.get("firestore", {}).get("rules") != "firestore.rules":
    violations.append("T-Shirt Art Firebase config must target the default database and its local combined rules copy")
if (APP_ROOT / "firestore.rules").read_text(encoding="utf-8") != (REPO_ROOT / "fighub/firestore.rules").read_text(encoding="utf-8"):
    violations.append("T-Shirt Art and FigHub Firebase configs must deploy identical combined Firestore rules")
if (APP_ROOT / "firestore.indexes.json").read_text(encoding="utf-8") != (REPO_ROOT / "fighub/firestore.indexes.json").read_text(encoding="utf-8"):
    violations.append("T-Shirt Art and FigHub Firebase configs must deploy identical combined Firestore indexes")

fighub_config = json.loads((REPO_ROOT / "fighub/firebase.json").read_text(encoding="utf-8"))
if fighub_config.get("firestore", {}).get("database", "(default)") != "(default)":
    violations.append("FigHub firebase.json must remain scoped to the default database")

for resource in (APP_ROOT / "android/app/src/main/res").rglob("*.xml"):
    if "fig_hub_splash" in resource.read_text(encoding="utf-8"):
        violations.append(f"{resource.relative_to(REPO_ROOT)} still references the old FigHub splash color")

android_gradle = (APP_ROOT / "android/app/build.gradle.kts").read_text(encoding="utf-8")
if 'applicationId = "com.tshirtart.app"' not in android_gradle:
    violations.append("Android applicationId must remain com.tshirtart.app")

for source in (APP_ROOT / "lib").rglob("*.dart"):
    content = source.read_text(encoding="utf-8")
    if re.search(r"(?:_firestore|_db)\s*\.collection\s*\(", content):
        violations.append(f"{source.relative_to(REPO_ROOT)} still accesses an un-namespaced root collection")
    if "CompanyFirebase.firestore.collection(" in content:
        violations.append(f"{source.relative_to(REPO_ROOT)} bypasses the T-Shirt Art collection namespace")

if violations:
    print("Company isolation checks failed:")
    for violation in violations:
        print(f"- {violation}")
    sys.exit(1)

print("Company isolation checks passed.")
