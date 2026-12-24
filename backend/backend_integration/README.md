# Backend changes for the GLANCE models

I have not seen your backend code. This folder is written against the endpoints the Flutter app already calls, so you only have to connect a few methods to your database. Everything that is not listed here stays as it is.

## What is in this folder

inference_client.py sends one photo to the inference service and gets back a result block and the heatmap pictures. It tries Modal first and then the demo laptop. analysis_job.py is the background job that replaces your old inference step. result_builder.py joins the blocks into the ai_result that the app reads. example_wiring.py shows the two endpoints that change. API_CONTRACT.md is the exact JSON. The tests folder holds tests that need no database and no network.

## Step 1: add the folder and the settings

Copy this folder into your backend project as a package. Install httpx. Set two environment variables. INFERENCE_URLS is a comma separated list, for example the Modal address first and the laptop address second. INFERENCE_API_KEY is the same long random string that you give the inference service. Never commit it.

## Step 2: write the four store methods

analysis_job.py asks for an object called a store. Write it once against your own code. load_images returns the decrypted photos of an assessment as StoredImage objects (image id, surface type, bytes). save_heatmap keeps a PNG under a text id. save_result keeps the ai_result JSON and the History fields. set_status sets analyzing, completed or failed. Your existing AES decryption code belongs inside load_images.

## Step 3: change the analyze endpoint

POST /assessments/{id}/analyze keeps its checks and its 202 answer. Replace only the line that runs the old inference with a background task that calls run_analysis. example_wiring.py shows how. The job sets the status to failed on any error, and the app already shows an error screen with a Try again button for that.

## Step 4: serve heatmaps by text id

GET /heatmaps/{heatmap_id} now receives ids such as nail_disease_7f8e9d0c. If your heatmaps table has a UUID primary key, change it to text. Keep the ownership check, and keep the PNG encrypted at rest, because it contains the patient photo.

## Step 5: add the History fields

In the code that builds each row of GET /assessments, return result_labels and top_condition from the saved summary. The old surface_types, risk_level and verdict_status stay.

## Step 6: run the tests

From the folder above this one, run: python -m pytest backend_integration. All of them should pass before you connect your database.

## Things to know

The backend sends the inference service only the photo, the surface type and a photo id. It never sends a patient name, age, code or any other patient data, and a test checks this. The surface validator that runs at upload time (the 422 for a wrong body part) is not touched. A cold Modal container needs a while to load the models, so the app now waits up to five minutes for a result, and the client waits up to five minutes for the service. Before a demo, set MIN_CONTAINERS to 1 in modal_app.py so one container stays warm.
