# GLANCE API contract for the model results

This file says exactly what the Flutter app now expects from the backend. Only three things change. Every other endpoint stays as it is.

## What changes

The ai_result object inside GET /v1/assessments/{id} has a new list called surfaces. Each item in that list is one result block, made by the inference service, for one photo. The rows of GET /v1/assessments (the History list) get one new field called result_labels. Heatmap ids are now strings such as nail_disease_7f8e9d0c, not UUIDs, so the heatmaps table needs a text id column.

## GET /v1/assessments/{id}, the ai_result object

When the status is completed, ai_result looks like this. This example is a nail photo where the disease model says Healthy_Nail and the anemia model says Anemic.

```json
{
  "result_id": "11223344-5566-7788-99aa-bbccddeeff00",
  "model_version": "glance-5-models-2026-12",
  "risk_level": "Moderate",
  "uncertainty": 0.4388,
  "needs_referral": false,
  "surfaces": [
    {
      "surface": "nail",
      "risk_level": "Moderate",
      "risk_source": "anemia",
      "result_labels": [
        "Anemia"
      ],
      "disease": {
        "label": "Healthy_Nail",
        "probabilities": {
          "ALM": 0.0004,
          "Blue_finger": 0.0006,
          "Clubbing": 0.0007,
          "Healthy_Nail": 0.9871,
          "Nail_Psoriasis": 0.0021,
          "Onychogryphosis": 0.0005,
          "Onychomycosis": 0.0079,
          "Pitting": 0.0007
        },
        "confidence": 0.9871,
        "uncertainty": 0.0129,
        "heatmap": "nail_disease_7f8e9d0c-1b2a-4c3d-8e9f-0a1b2c3d4e5f"
      },
      "anemia": {
        "call": "Anemic",
        "p_anemic": 0.5612,
        "uncertainty": 0.4388,
        "heatmap": "nail_anemia_7f8e9d0c-1b2a-4c3d-8e9f-0a1b2c3d4e5f",
        "heatmap_available": true
      },
      "quality": {
        "ok": true,
        "message": null
      },
      "disclaimer": "AI-assisted pre-screening only, not a diagnosis",
      "photo_id": "7f8e9d0c-1b2a-4c3d-8e9f-0a1b2c3d4e5f"
    }
  ],
  "predictions": []
}
```

## What each field means

risk_level is the worst risk of all surfaces, written exactly Low, Moderate or High. needs_referral is true when risk_level is High. The app shows a "Referral recommended" tag from it. The rule lives in result_builder.py, so it is one line to change. uncertainty is the largest uncertainty of any model part, from 0 to 1. The predictions list is always empty now. The app still accepts the old format when surfaces is missing, so old results in the database still open.

Inside a block, surface is oral, nail or eye. The app also accepts the database names oral_cavity, fingernails and conjunctiva. result_labels is the short answer for that surface, for example ["Anemia"] or ["Anemia", "ALM"]. risk_source says what caused the risk and is one of disease, anemia, both or none. disease.label is the raw class name from the model (Healthy_Nail, ALM, Uveitis and so on). The app turns it into a readable name. disease.confidence is the top probability. anemia is missing for oral photos. anemia.p_anemic is a rough guide, and the app turns it into the word Unlikely (below 35%), Possible (35% to under 65%) or Likely (65% and up). If anemia.heatmap_available is false, the app hides the anemia heatmap.

photo_id is the id of the stored photo. It is the only field that is not in Jaffar's guide. The app needs it to fetch the original photo for the PDF report (GET /v1/images/{photo_id}). It is the same id that the inference service puts at the end of the heatmap ids.

## Never send these to the app

The nail margin in g/dL (margin_g_dl) and any Hb number stay in the backend log. GLANCE never shows an Hb number. The inference service returns them in a separate log object, and analysis_job.py writes that object to the log and drops it. The ai_result that you store must not contain it.

## GET /v1/assessments, the History list

Each row keeps its current fields. Add result_labels, a list of strings such as ["Anemia", "ALM"]. Keep top_condition too. It is now the finding behind the risk level: the disease label, the word Anemia, or the word Healthy. summary_fields() in result_builder.py makes both fields. The app filters History by condition, and a row matches when any of its result_labels is selected.

## GET /v1/heatmaps/{heatmap_id}

It returns a PNG, as before, with the Bearer token. The PNG is already the photo with the colours on top (blue is low, red is high), so the app shows it as it is. It is square: 224 by 224 for nail and eye, 512 by 512 for oral. Because it contains the patient photo, keep it with the same protection as the photos (encrypted at rest, same ownership check).

## Surface names

The app and the database say oral_cavity, fingernails and conjunctiva. The inference service says oral, nail and eye. inference_client.py converts between them. Tongue and palm have no model yet, so photos of those surfaces are skipped.

## Risk levels

Nail: ALM is High. Any other nail disease is Moderate. Healthy_Nail is Low. Eye: Uveitis is High. Cataract, Conjunctivitis and Eyelid are Moderate. Healthy is Low. Oral: OCA and OPMD are High. Benign is Moderate. Healthy is Low. For nail and eye, Anemic counts as Moderate. When both models find something, the result has both labels and the risk is the higher one. Neither model overrides the other. These rules are in inference_service/glance_infer/blocks.py and are covered by tests.
