/// LIVE-CAPTURED API fixtures with provenance - captured 2026-11-28 from the
/// real services for test determinism. Not synthetic, not app output.
/// - liveFdaTylenolJson: GET https://api.fda.gov/drug/label.json?search=openfda.brand_name:"TYLENOL"&limit=1
/// - liveNominatimJson: GET https://nominatim.openstreetmap.org/reverse?lat=18.52&lon=73.85&format=jsonv2&zoom=16
/// - liveGeosearchJson: GET https://en.wikipedia.org/w/api.php?action=query&list=geosearch&gscoord=18.52|73.85&gsradius=1000&gslimit=5&format=json
library;

const liveFdaTylenolJson = r'''
{
  "meta": {
    "disclaimer": "Do not rely on openFDA to make decisions regarding medical care. While we make every effort to ensure that data is accurate, you should assume all results are unvalidated. We may limit or otherwise restrict your access to the API in line with our Terms of Service.",
    "terms": "https://open.fda.gov/terms/",
    "license": "https://open.fda.gov/license/",
    "last_updated": "2026-11-27",
    "results": {
      "skip": 0,
      "limit": 1,
      "total": 112
    }
  },
  "results": [
    {
      "spl_product_data_elements": [
        "TYLENOL Extra Strength acetaminophen CARNAUBA WAX FD&C RED NO. 40 FD&C YELLOW NO. 6 ALUMINUM OXIDE HYPROMELLOSE, UNSPECIFIED FERROSOFERRIC OXIDE MAGNESIUM STEARATE POLYETHYLENE GLYCOL, UNSPECIFIED POLYSORBATE 80 POWDERED CELLULOSE WATER SODIUM STARCH GLYCOLATE TYPE A SUCRALOSE TITANIUM DIOXIDE ACETAMINOPHEN ACETAMINOPHEN TYLENOL;500"
      ],
      "spl_unclassified_section": [
        "Drug Facts"
      ],
      "active_ingredient": [
        "Active ingredient (in each tablet) Acetaminophen 500 mg"
      ],
      "purpose": [
        "Purpose Pain reliever/fever reducer"
      ],
      "indications_and_usage": [
        "Uses temporarily relieves minor aches and pains due to: the common cold headache backache minor pain of arthritis toothache muscular aches premenstrual and menstrual cramps temporarily reduces fever"
      ],
      "warnings": [
        "Warnings Liver warning This product contains acetaminophen. Severe liver damage may occur if you take more than 4,000 mg of acetaminophen in 24 hours with other drugs containing acetaminophen 3 or more alcoholic drinks every day while using this product Allergy alert: acetaminophen may cause severe skin reactions. Symptoms may include: skin reddening blisters rash If a skin reaction occurs, stop use and seek medical help right away. Do not use with any other drug containing acetaminophen (prescription or nonprescription). If you are not sure whether a drug contains acetaminophen, ask a doctor or pharmacist. if you are allergic to acetaminophen or any of the inactive ingredients in this product Ask a doctor before use if you have liver disease Ask a doctor or pharmacist before use if you are taking the blood thinning drug warfarin Stop use and ask a doctor if pain gets worse or lasts more than 10 days fever gets worse or lasts more than 3 days new symptoms occur redness or swelling is present These could be signs of a serious condition. If pregnant or breast-feeding, ask a health professional before use. Keep out of reach of children. Overdose warning In case of overdose, get medical help or contact a Poison Control Center right away. (1-800-222-1222) Quick medical attention is critical for adults as well as for children even if you do not notice any signs or symptoms."
      ],
      "do_not_use": [
        "Do not use with any other drug containing acetaminophen (prescription or nonprescription). If you are not sure whether a drug contains acetaminophen, ask a doctor or pharmacist. if you are allergic to acetaminophen or any of the inactive ingredients in this product"
      ],
      "ask_doctor": [
        "Ask a doctor before use if you have liver disease"
      ],
      "ask_doctor_or_pharmacist": [
        "Ask a doctor or pharmacist before use if you are taking the blood thinning drug warfarin"
      ],
      "stop_use": [
        "Stop use and ask a doctor if pain gets worse or lasts more than 10 days fever gets worse or lasts more than 3 days new symptoms occur redness or swelling is present These could be signs of a serious condition."
      ],
      "pregnancy_or_breast_feeding": [
        "If pregnant or breast-feeding, ask a health professional before use."
      ],
      "keep_out_of_reach_of_children": [
        "Keep out of reach of children."
      ],
      "dosage_and_administration": [
        "Directions do not take more than directed (see overdose warning ) adults and children 12 years and over take 2 tablets every 6 hours while symptoms last do not take more than 6 tablets in 24 hours, unless directed by a doctor do not use for more than 10 days unless directed by a doctor children under 12 years ask a doctor"
      ],
      "dosage_and_administration_table": [
        "<table width=\"65%\" styleCode=\"Noautorules\"><col width=\"25%\" align=\"left\" valign=\"top\"/><col width=\"75%\" align=\"left\" valign=\"top\"/><tbody><tr styleCode=\"Botrule\"><td styleCode=\"Toprule Rrule\">adults and children 12 years and over</td><td styleCode=\"Toprule\"><list listType=\"unordered\" styleCode=\"Square\"><item>take 2 tablets every 6 hours while symptoms last</item><item>do not take more than 6 tablets in 24 hours, unless directed by a doctor</item><item>do not use for more than 10 days unless directed by a doctor</item></list></td></tr><tr><td styleCode=\"Rrule\">children under 12 years</td><td>ask a doctor</td></tr></tbody></table>"
      ],
      "storage_and_handling": [
        "Other information store between 20-25°C (68-77°F) do not use if neck band or foil inner seal imprinted with \"TYLENOL\" is broken or missing"
      ],
      "inactive_ingredient": [
        "Inactive ingredients carnauba wax, FD&C red no. 40 aluminum lake, FD&C yellow no. 6 aluminum lake, hypromellose, iron oxide, magnesium stearate, modified starch may contain , polyethylene glycol, polysorbate 80, powdered cellulose, pregelatinized starch, purified water, sodium starch glycolate, sucralose, titanium dioxide"
      ],
      "questions": [
        "Questions or comments? call 1-877-895-3665 (toll-free) or 215-273-8755 (collect)"
      ],
      "package_label_principal_display_panel": [
        "PRINCIPAL DISPLAY PANEL NDC 50580-590-02 Extra Strength TYLENOL ® FOR ADULTS Acetaminophen Pain Reliever Fever Reducer COATED TABLETS Actual Size 100 Tablets 500 mg each Principal Display Panel"
      ],
      "set_id": "015a6179-bacb-452d-b594-4de628ddc11d",
      "id": "22d94fd9-9488-a812-e063-6394a90a7ffc",
      "effective_time": "20241107",
      "version": "11",
      "openfda": {
        "application_number": [
          "M013"
        ],
        "brand_name": [
          "TYLENOL Extra Strength"
        ],
        "generic_name": [
          "ACETAMINOPHEN"
        ],
        "manufacturer_name": [
          "Kenvue Brands LLC"
        ],
        "product_ndc": [
          "50580-590"
        ],
        "product_type": [
          "HUMAN OTC DRUG"
        ],
        "route": [
          "ORAL"
        ],
        "substance_name": [
          "ACETAMINOPHEN"
        ],
        "rxcui": [
          "198440",
          "209459"
        ],
        "spl_id": [
          "22d94fd9-9488-a812-e063-6394a90a7ffc"
        ],
        "spl_set_id": [
          "015a6179-bacb-452d-b594-4de628ddc11d"
        ],
        "package_ndc": [
          "50580-590-01",
          "50580-590-02",
          "50580-590-03",
          "50580-590-04",
          "50580-590-05",
          "50580-590-06"
        ],
        "is_original_packager": [
          true
        ],
        "unii": [
          "362O9ITL9D"
        ]
      }
    }
  ]
}
''';

const liveNominatimJson = r'''
{"place_id":248927220,"licence":"Data © OpenStreetMap contributors, ODbL 1.0. http://osm.org/copyright","osm_type":"way","osm_id":22840876,"lat":"18.5198629","lon":"73.8500070","category":"highway","type":"residential","place_rank":26,"importance":0.0534022697795071,"addresstype":"residential","name":"Omkareshwar Path","display_name":"Omkareshwar Path, Shaniwar Peth, Pune, Pune City Subdistrict, Pune, Maharashtra, 411001, India","address":{"road":"Omkareshwar Path","suburb":"Shaniwar Peth","city":"Pune","county":"Pune City Subdistrict","state_district":"Pune","state":"Maharashtra","ISO3166-2-lvl4":"IN-MH","postcode":"411001","country":"India","country_code":"in"},"boundingbox":["18.5194629","18.5198694","73.8499303","73.8519058"]}
''';

const liveGeosearchJson = r'''
{"batchcomplete":"","query":{"geosearch":[{"pageid":50883075,"ns":0,"title":"Jambavade","lat":18.5192746,"lon":73.8505322,"dist":98.3,"primary":""},{"pageid":23860760,"ns":0,"title":"Shaniwar Peth, Pune","lat":18.520875,"lon":73.85150833333333,"dist":186.4,"primary":""},{"pageid":66205042,"ns":0,"title":"Chhatrapati Sambhaji Udyan metro station","lat":18.52014,"lon":73.84761,"dist":252.5,"primary":""},{"pageid":6517448,"ns":0,"title":"Aundh, Pune","lat":18.52241111111111,"lon":73.84859444444444,"dist":306.3,"primary":""},{"pageid":37485487,"ns":0,"title":"Bal Gandharva Ranga Mandir","lat":18.52241111111111,"lon":73.84859444444444,"dist":306.3,"primary":""}]}}
''';
