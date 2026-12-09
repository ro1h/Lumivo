# Chinese subtitle test data in this file is written with \u escapes.
import json
import os
from contextlib import closing
from pathlib import Path
import sqlite3
import tempfile
import unittest

from gamesub.police_metadata import PoliceCatalog, PoliceState, update_from_audio_id
from gamesub.police_ui_metadata import annotation_is_accepted, common_effects, materialize_effects


def effect(target, values, *, operation="set", scope="current", source="unknown", certainty="asserted", **extra):
    return dict(target=target, operation=operation, values=values,
                qualifiers=dict(time_scope=scope, evidence_source=source, certainty=certainty, **extra))


def document(effects, *, reviewers=None, relevance="update", parameters=()):
    return dict(category="police_radio", metadata_status="agent_reviewed_resource_subtitle",
                confirmed=dict(parameters=list(parameters)),
                ui_annotation=dict(review_status="accepted", ui_relevance=relevance,
                    reviewers=reviewers if reviewers is not None else ["author-A", "reviewer-B"],
                    speaker_role="officer", effects=effects))


class ReviewedStateTests(unittest.TestCase):
    def setUp(self):
        self.state = PoliceState()
        self.sequence = 0

    def apply(self, *effects, at=None):
        self.sequence += 1
        stamp = float(at if at is not None else self.sequence)
        self.state.apply(dict(confirmed=True, occurrence=str(self.sequence), updatedAt=stamp,
                              asset_id="test-"+str(self.sequence), updates={"_ui_effects": list(effects)}))
        return self.state.snapshot()

    def test_lost_then_direct_visual_restores_without_static_regained_annotation(self):
        self.apply(effect("visual", {"state":"lost"}, source="officer"))
        result = self.apply(effect("visual", {"state":"visual"}, source="officer"))
        self.assertEqual(result["visual"]["state"], "regained")

    def test_cctv_keeps_direct_lost_then_direct_report_still_restores(self):
        self.apply(effect("visual", {"state":"lost"}, source="officer"))
        interim = self.apply(effect("visual", {"state":"reported"}, source="cctv", scope="unspecified"))
        self.assertEqual(interim["visual"]["state"], "lost")
        result = self.apply(effect("visual", {"state":"visual"}, source="officer"))
        self.assertEqual(result["visual"]["state"], "regained")

    def test_historical_vehicle_cannot_overwrite_newer_confirmed_vehicle(self):
        self.apply(effect("mobility", {"mode":"car","model":"\u65b0\u8f66","modelKey":"new","colorKey":"blue"}))
        result = self.apply(effect("mobility", {"mode":"car","model":"\u65e7\u8f66","modelKey":"old","colorKey":"gold"}, scope="historical"))
        self.assertEqual(result["mobility"]["model"], "\u65b0\u8f66")
        self.assertEqual(result["mobility"]["updatedAt"], 1)

    def test_repeated_historical_reminder_keeps_observation_clock(self):
        fact = effect("mobility", {"mode":"car","model":"\u65e7\u8f66","modelKey":"old"}, scope="historical")
        self.apply(fact, at=10)
        result = self.apply(fact, at=40)
        self.assertEqual(result["mobility"]["updatedAt"], 10)

    def test_replace_police_vehicle_clears_old_model_colour_but_not_appearance_or_visual(self):
        self.apply(effect("mobility", {"mode":"car","model":"\u65e7\u8dd1\u8f66","modelKey":"old","colorKey":"red","era":"old"}),
                   effect("visual", {"state":"lost"}, source="officer"),
                   effect("appearance", {"description":"\u5065\u58ee","subjectId":"unattributed"}))
        result = self.apply(effect("mobility", {"mode":"unknown","vehicleClass":"\u8b66\u7528\u8f66\u8f86","vehicleClassKey":"police vehicle"}, operation="replace"))
        self.assertNotIn("model", result["mobility"])
        self.assertNotIn("colorKey", result["mobility"])
        self.assertNotIn("era", result["mobility"])
        self.assertEqual(result["visual"]["state"], "lost")
        self.assertEqual(result["appearance"]["description"], "\u5065\u58ee")

    def test_unit_destination_does_not_become_suspect_location(self):
        self.apply(effect("location", {"place":"\u5acc\u72af\u8857\u9053","role":"reported"}))
        result = self.apply(effect("location", {"place":"\u652f\u63f4\u76ee\u7684\u5730","role":"unit_destination"}),
                            effect("deployment", {"unit":"\u7a7a\u4e2d\u5355\u4f4d","stage":"en_route"}))
        self.assertEqual(result["location"]["place"], "\u5acc\u72af\u8857\u9053")
        self.assertEqual(result["deployments"][0]["stage"], "en_route")

    def test_incident_location_never_overwrites_existing_suspect_location(self):
        self.apply(effect("location", {"place":"\u5acc\u72af\u8857\u9053","role":"reported"}))
        result = self.apply(effect("location", {"place":"\u8b66\u60c5\u5730\u70b9","role":"incident_site"}, source="witness"))
        self.assertEqual(result["location"]["place"], "\u5acc\u72af\u8857\u9053")

    def test_display_location_switches_between_known_and_deployment_without_corrupting_position(self):
        self.apply(effect("location", {"place":"\u5acc\u72af\u8857\u9053","role":"last_seen"}))
        result = self.apply(effect("location", {"place":"\u8def\u53e3","role":"police_destination"},
                                   scope="future", subject_scope="responding_police_units"))
        self.assertEqual(result["displayLocation"]["kind"], "deployment")
        self.assertEqual(result["displayLocation"]["place"], "\u8def\u53e3")
        self.assertEqual(result["location"]["place"], "\u5acc\u72af\u8857\u9053")
        result = self.apply(effect("location", {"place":"\u6848\u53d1\u5546\u5e97","role":"incident_site"},source="witness"))
        self.assertEqual(result["displayLocation"]["kind"], "known")
        self.assertEqual(result["displayLocation"]["place"], "\u6848\u53d1\u5546\u5e97")
        self.assertEqual(result["location"]["place"], "\u5acc\u72af\u8857\u9053")

    def test_route_and_other_entities_are_caption_only_for_the_display_location(self):
        self.apply(effect("location", {"place":"\u6d77\u6ee9","role":"reported"}))
        for role in ("passed_landmark","suspect_destination","departed_from","officer_incident_site",
                     "abandoned_vehicle_site","caller_origin","victim_location"):
            result = self.apply(effect("location", {"place":"\u4e0d\u80fd\u9876\u66ff\u7684\u4f4d\u7f6e","role":role}))
            self.assertEqual(result["displayLocation"]["place"], "\u6d77\u6ee9", role)

    def test_all_police_location_roles_share_the_deployment_row(self):
        for role in ("unit_destination","police_destination","deployment_destination","support_destination",
                     "search_area","police_search_area","roadblock_site"):
            result = self.apply(effect("location", {"place":role,"role":role}))
            self.assertEqual(result["displayLocation"]["kind"], "deployment", role)

    def test_reported_support_mention_preserves_confirmed_deployment(self):
        self.apply(effect("deployment", {"unit":"\u7a7a\u4e2d\u5355\u4f4d","stage":"on_scene"}))
        result = self.apply(effect("deployment", {"unit":"\u7a7a\u4e2d\u5355\u4f4d","stage":"reported"}))
        self.assertEqual(result["deployments"][0]["stage"], "on_scene")
        self.assertEqual(result["deployments"][0]["updatedAt"], 1)

    def test_location_retraction_also_clears_the_display_projection(self):
        self.apply(effect("location", {"place":"\u6d77\u6ee9","role":"reported"}))
        result = self.apply(effect("clear", {"scope":"location"},operation="clear"))
        self.assertNotIn("displayLocation", result)

    def test_historical_location_restored_after_deployment_retains_observation_time(self):
        fact = effect("location", {"place":"\u96a7\u9053","role":"last_seen"},scope="historical")
        self.apply(fact,at=10)
        self.apply(effect("location", {"place":"\u8def\u53e3","role":"roadblock_site"}),at=20)
        result = self.apply(fact,at=30)
        self.assertEqual(result["displayLocation"]["kind"], "known")
        self.assertEqual(result["displayLocation"]["updatedAt"], 10)
        self.assertEqual(result["displayLocation"]["reportedAt"], 30)

    def test_officer_injury_does_not_infer_death_or_change_wanted_phase(self):
        self.apply(effect("wantedPhase", {"state":"pursuit"}))
        result = self.apply(effect("majorEvent", {"kind":"officer_injured","label":"\u8b66\u5458\u4e2d\u5f39"}))
        self.assertEqual(result["majorEvent"]["kind"], "officer_injured")
        self.assertEqual(result["wantedPhase"]["state"], "pursuit")

    def test_possible_weapon_does_not_become_confirmed(self):
        result = self.apply(effect("threat", {"certainty":"suspected","label":"\u53ef\u80fd\u643a\u5e26\u6b66\u5668"}, certainty="possible"))
        self.assertEqual(result["threat"]["certainty"], "suspected")

    def test_future_foot_transition_keeps_present_vehicle(self):
        self.apply(effect("mobility", {"mode":"car","vehicleClass":"\u6c7d\u8f66"}))
        result = self.apply(effect("mobility", {"mode":"foot"}, scope="future"))
        self.assertEqual(result["mobility"]["mode"], "car")

    def test_two_people_and_two_units_in_one_sentence_survive(self):
        result = self.apply(
            effect("clothing", {"subjectId":"suspect_a","parts":{"top":{"description":"\u5939\u514b","colorKey":"red"}}}),
            effect("clothing", {"subjectId":"suspect_b","parts":{"headgear":{"description":"\u68d2\u7403\u5e3d"}}}),
            effect("deployment", {"unit":"\u7a7a\u4e2d\u5355\u4f4d","stage":"requested"}),
            effect("deployment", {"unit":"\u6218\u672f\u5355\u4f4d","stage":"en_route"}))
        self.assertEqual({p["subjectId"] for p in result["clothing"]}, {"suspect_a","suspect_b"})
        self.assertEqual({p["unit"] for p in result["deployments"]}, {"\u7a7a\u4e2d\u5355\u4f4d","\u6218\u672f\u5355\u4f4d"})
        self.assertEqual(result["clothing"][0]["parts"]["top"]["type"], "\u5939\u514b")

    def test_unknown_location_source_is_not_filled_with_officer(self):
        result = self.apply(effect("location", {"place":"\u8857\u9053","source":"unknown","role":"reported"}))
        self.assertEqual(result["location"]["source"], "")
        self.assertEqual(result["_uiFactMeta"]["location"]["evidence_source"], "unknown")

    def test_scoped_retraction_does_not_clear_unrelated_facts(self):
        self.apply(effect("visual", {"state":"suspected"}), effect("mobility", {"mode":"car","vehicleClass":"\u6c7d\u8f66"}))
        result = self.apply(effect("clear", {"scope":["suspected_visual"]}, operation="clear"))
        self.assertNotIn("visual", result)
        self.assertEqual(result["mobility"]["vehicleClass"], "\u6c7d\u8f66")

    def test_standdown_clears_without_inventing_inactive(self):
        self.apply(effect("visual", {"state":"visual"}))
        result = self.apply(effect("clear", {"scope":"all"}, operation="clear"),
                            effect("search", {"state":"standdown"}))
        self.assertNotIn("visual", result)
        self.assertNotIn("wantedPhase", result)
        self.assertEqual(result["search"]["state"], "standdown")

    def test_specific_other_shooter_does_not_clear_the_current_target_visual(self):
        self.apply(effect("visual", {"state":"visual"}, source="officer"))
        result = self.apply(effect("visual", {"state":"lost"}, source="officer", subject_scope="shooter"))
        self.assertEqual(result["visual"]["state"], "visual")

    def test_officers_own_movement_does_not_become_suspect_movement(self):
        self.apply(effect('mobility',{'mode':'car','model':'\u5acc\u72af\u8f66\u8f86'}))
        result=self.apply(effect('mobility',{'mode':'foot'},subject_scope='speaker_unit'))
        self.assertEqual(result['mobility']['mode'],'car')

    def test_unattributed_person_cannot_overwrite_bound_suspects_vehicle(self):
        self.apply(effect("appearance", {"subjectId":"suspect_a","description":"\u5acc\u72afA\u5916\u89c2"}),
                   effect("mobility", {"mode":"vehicle","vehicleClass":"\u6c7d\u8f66"}))
        result = self.apply(effect("mobility", {"mode":"on_foot"}, operation="replace", subject_scope="unassigned_male"))
        self.assertEqual(result["mobility"]["mode"], "vehicle")

    def test_partial_vehicle_description_preserves_known_mode_and_model(self):
        self.apply(effect("mobility", {"mode":"vehicle","model":"\u5df2\u901a\u62a5\u8f66\u578b"}))
        result = self.apply(effect("mobility", {"modifier":"\u7834\u635f"}))
        self.assertEqual(result["mobility"]["model"], "\u5df2\u901a\u62a5\u8f66\u578b")
        self.assertIn("\u7834\u635f", result["mobility"]["description"])

    def test_swimming_and_airborne_display_without_guessing_a_boat_or_aircraft(self):
        result = self.apply(effect("mobility", {"mode":"swimming"}, operation="replace"))
        self.assertEqual(result["mobility"]["description"], "\u6e38\u6cf3")
        self.assertEqual(result['mobility']['mode'],'foot')
        self.assertEqual(result['mobility']['reportedMode'],'swimming')
        self.assertEqual(self.state.status['mobility']['mode'],'swimming')
        result = self.apply(effect("mobility", {"mode":"airborne"}, operation="replace"))
        self.assertEqual(result["mobility"]["description"], "\u7a7a\u4e2d\u79fb\u52a8")

    def test_appearance_attributes_merge_and_clear_locally_for_explicit_person(self):
        self.apply(effect("appearance", {"subjectId":"suspect_a","description":"\u5065\u58ee"}),
                   effect("appearance", {"subjectId":"suspect_a","description":"\u592a\u9633\u955c","attribute":"eyewear"}),
                   effect("appearance", {"subjectId":"suspect_a","description":"\u79c3\u5934","attribute":"hair"}))
        result = self.apply(effect("appearance", {"subjectId":"suspect_a","attribute":"eyewear"}, operation="clear"))
        person = result["appearances"][0]
        self.assertEqual(person["description"], "\u5065\u58ee · \u79c3\u5934")
        self.assertNotIn("eyewear", person["attributes"])

    def test_unattributed_appearance_does_not_combine_different_reports(self):
        self.apply(effect("appearance", {"subjectId":"unattributed","description":"\u79c3\u5934","attribute":"hair"}))
        result = self.apply(effect("appearance", {"subjectId":"unattributed","description":"\u592a\u9633\u955c","attribute":"eyewear"}))
        self.assertEqual(result["appearance"]["description"], "\u592a\u9633\u955c")

    def test_confirmed_named_people_keep_separate_appearance_updates(self):
        self.apply(effect("appearance", {"subjectId":"jason_duval", "identityConfirmed":True, "name":"\u6770\u68ee·\u675c\u74e6\u5c14"}))
        self.apply(effect("appearance", {"subjectId":"lucia_caminos", "identityConfirmed":True, "name":"\u9732\u897f\u5a05·\u5361\u7c73\u8bfa\u65af"}))
        result = self.apply(effect("appearance", {"subjectId":"jason_duval", "attribute":"eyewear", "description":"\u592a\u9633\u955c"}))
        people = {p["subjectId"]:p for p in result.get("appearances", [])}
        self.assertEqual(set(people), {"jason_duval", "lucia_caminos"})
        self.assertEqual(people["jason_duval"]["description"], "\u592a\u9633\u955c")
        self.assertEqual(people["lucia_caminos"]["description"], "")
        self.assertEqual(people["lucia_caminos"]["updatedAt"], 2)

    def test_single_disabled_air_unit_does_not_erase_fleet_on_scene(self):
        self.apply(effect("deployment", {"unit":"\u7a7a\u4e2d\u5355\u4f4d","stage":"on_scene"}))
        result = self.apply(effect("deployment", {"unit":"\u7a7a\u4e2d\u5355\u4f4d","stage":"unavailable", "instanceScope":"single_unspecified","label":"\u4e00\u67b6\u76f4\u5347\u673a\u53d7\u635f"}))
        self.assertEqual(result["deployments"][0]["stage"], "on_scene")
        self.assertEqual(result["majorEvent"]["label"], "\u4e00\u67b6\u76f4\u5347\u673a\u53d7\u635f")

    def test_future_arrival_does_not_become_arrived(self):
        result = self.apply(effect("deployment", {"unit":"\u6218\u672f\u5355\u4f4d","stage":"on_scene"}, scope="future"))
        self.assertNotIn("deployments", result)

    def test_suspect_destination_does_not_become_current_location(self):
        self.apply(effect("location", {"place":"\u5f53\u524d\u8def\u6bb5","role":"reported"}))
        result = self.apply(effect("location", {"place":"\u6b63\u5728\u524d\u5f80\u7684\u673a\u573a","role":"suspect_destination"}))
        self.assertEqual(result["location"]["place"], "\u5f53\u524d\u8def\u6bb5")

    def test_missing_reporter_does_not_retract_another_units_backup(self):
        self.apply(effect("deployment", {"unit":"\u7a7a\u4e2d\u5355\u4f4d","stage":"en_route"}))
        result = self.apply(effect("clear", {"scope":"deployment","unit":"\u7a7a\u4e2d\u5355\u4f4d","reference":"speaker_last_backup_request"}, operation="clear"))
        self.assertEqual(result["deployments"][0]["stage"], "en_route")

    def test_possible_report_cannot_replace_asserted_vehicle_or_location(self):
        self.apply(effect("mobility", {"mode":"car","model":"\u5df2\u786e\u8ba4\u8f66\u578b"},source="officer"),
                   effect("location", {"place":"\u5df2\u786e\u8ba4\u4f4d\u7f6e","source":"officer"},source="officer"))
        result = self.apply(effect("mobility", {"mode":"foot"},operation="replace",certainty="possible"),
                            effect("location", {"place":"\u53ef\u80fd\u5339\u914d\u4f4d\u7f6e"},certainty="possible"))
        self.assertEqual(result["mobility"]["model"],"\u5df2\u786e\u8ba4\u8f66\u578b")
        self.assertEqual(result["location"]["place"],"\u5df2\u786e\u8ba4\u4f4d\u7f6e")

    def test_same_utterance_unattributed_hair_and_colour_both_survive(self):
        result = self.apply(effect("appearance", {"subjectId":"unattributed","attribute":"hair","description":"\u77ed\u53d1"}),
                            effect("appearance", {"subjectId":"unattributed","attribute":"hair_color","description":"\u9ed1\u8272"}))
        self.assertEqual(result["appearance"]["description"],"\u77ed\u53d1 · \u9ed1\u8272")

    def test_same_utterance_unattributed_garments_both_survive(self):
        result = self.apply(effect("clothing", {"subjectId":"unattributed","parts":{"headgear":{"type":"\u5e3d\u5b50"}}}),
                            effect("clothing", {"subjectId":"unattributed","parts":{"top":{"type":"\u5939\u514b"}}}))
        self.assertEqual(set(result["clothing"][0]["parts"]),{"headgear","top"})

    def test_native_standdown_scope_clears_all_police_hud(self):
        self.apply(effect("mobility", {"mode":"car"}),effect("threat", {"label":"\u786e\u8ba4\u6301\u68b0"}))
        result = self.apply(effect("clear", {"scope":"all_police_hud"},operation="clear"))
        self.assertNotIn("mobility",result)
        self.assertNotIn("threat",result)

    def test_first_direction_only_report_is_retained_without_inventing_place(self):
        result = self.apply(effect("location", {"role":"route","direction":"\u5411\u5317"}))
        self.assertEqual(result["location"]["direction"],"\u5411\u5317")
        self.assertFalse(result["location"]["place"])

    def test_severe_vehicle_damage_description_is_preserved(self):
        self.apply(effect("mobility", {"mode":"car","model":"\u5df2\u901a\u62a5\u8f66\u578b"}))
        result = self.apply(effect("mobility", {"description":"\u8f66\u8f86\u4e25\u91cd\u53d7\u635f"}))
        self.assertIn("\u8f66\u8f86\u4e25\u91cd\u53d7\u635f",result["mobility"]["description"])
        self.assertIn("\u5df2\u901a\u62a5\u8f66\u578b",result["mobility"]["description"])

    def test_ordinary_unit_notice_does_not_cut_off_active_officer_casualty(self):
        self.apply(effect("majorEvent", {"kind":"officer_killed","label":"\u8b66\u5458\u9635\u4ea1"}),at=10)
        result = self.apply(effect("deployment", {"unit":"\u7a7a\u4e2d\u5355\u4f4d","stage":"unavailable","instanceScope":"single_unspecified"}),at=11)
        self.assertEqual(result["majorEvent"]["kind"],"officer_killed")

    def test_possible_identity_does_not_create_a_confirmed_badge(self):
        result=self.apply(effect('appearance',{'subjectId':'unattributed','identityConfirmed':True},certainty='possible'))
        self.assertFalse(result['appearance'].get('identityConfirmed'))
        self.assertTrue(result['appearance']['identityCandidate'])

    def test_third_suspect_is_kept_in_data_but_not_in_two_person_hud(self):
        result=self.apply(effect('appearance',{'subjectId':'suspect_c','description':'\u7b2c\u4e09\u4eba\u539f\u751f\u63cf\u8ff0'}))
        self.assertEqual(result['appearances'],[])
        self.assertEqual(self.state.status['appearances'][0]['subjectId'],'suspect_c')

    def test_possibility_reaches_existing_hud_value_without_mutating_raw_facts(self):
        result=self.apply(effect('location',{'place':'\u67d0\u8857\u9053'},certainty='possible'))
        self.assertEqual(result['location']['place'],'\u53ef\u80fd\uff1a\u67d0\u8857\u9053')
        self.assertEqual(self.state.status['location']['place'],'\u67d0\u8857\u9053')


class BindingTests(unittest.TestCase):
    def test_single_agent_policy_requires_explicit_policy_and_real_annotation(self):
        initial=dict(review_status='annotated',ui_relevance='update',effects=[effect('visual',{'state':'reported'})])
        doc=document(initial['effects'],reviewers=['author-A'])
        self.assertFalse(annotation_is_accepted(doc))
        doc['ui_annotation']['review_policy']='single_agent'
        self.assertTrue(annotation_is_accepted(doc))
        doc['ui_annotation']['review_status']='pending'
        self.assertFalse(annotation_is_accepted(doc))

    def test_untyped_clothing_is_reported_before_reaching_the_reducer(self):
        values,issues=materialize_effects({'effects':[effect('clothing',{'subjectId':'unattributed','parts':{'top':['\u6d45\u7070\u8272T\u6064']}})]},{})
        self.assertFalse(values)
        self.assertIn('typed objects',issues[0]['reason'])

    def test_legacy_literal_garment_is_wrapped_without_inventing_a_colour(self):
        values,issues=materialize_effects({'effects':[effect('clothing',{'subjectId':'unattributed','parts':{'headgear':'\u9762\u7f69'}})]},{})
        self.assertFalse(issues)
        part=values[0]['values']['parts']['headgear']
        self.assertEqual(part['type'],'\u9762\u7f69')
        self.assertNotIn('colorKey',part)

    def test_duplicate_different_slot_values_are_not_arbitrarily_selected(self):
        params = [{"slot_name":"street","value_en":s,"value_zh":s,"value_basis":"verified_original_grammar_expansion"} for s in ("First","Second")]
        effects, issues = materialize_effects({"effects":[effect("location", {"place":{"slot":["street"]}})]},
                                             {"confirmed":{"parameters":params}})
        self.assertEqual(effects, [])
        self.assertIn("Conflicting", issues[0]["reason"])

    def test_missing_weak_effect_does_not_drop_unambiguous_fact(self):
        record = {"effects":[effect("mobility", {"vehicleClass":"\u8b66\u7528\u8f66\u8f86"}),
                             effect("location", {"place":{"slot":["street"]}})]}
        effects, issues = materialize_effects(record, {})
        self.assertEqual(effects[0]["values"]["vehicleClass"], "\u8b66\u7528\u8f66\u8f86")
        self.assertEqual(len(effects), 1)
        self.assertEqual(len(issues), 1)

    def test_colour_uses_verified_english_key_and_place_keeps_native_value(self):
        params = [dict(slot_name="a color",value_en="a gold",value_zh="\u91d1\u8272",value_basis="verified_original_grammar_expansion"),
                  dict(slot_name="street",value_en="Main St",value_zh="\u4e3b\u8857",value_basis="verified_original_grammar_expansion")]
        record = {"effects":[effect("mobility", {"colorKey":{"slot":["a color"],"transform":"color_key"}}),
                             effect("location", {"place":{"slot":["street"],"transform":"place_name"}})]}
        effects, issues = materialize_effects(record, {"confirmed":{"parameters":params}})
        self.assertFalse(issues)
        self.assertEqual(effects[0]["values"]["colorKey"], "gold")
        self.assertEqual(effects[1]["values"]["place"], "\u4e3b\u8857")

    def test_alias_intersection_keeps_only_common_facts(self):
        visual, phase = effect("visual", {"state":"visual"}), effect("wantedPhase", {"state":"pursuit"})
        self.assertEqual(common_effects([[visual,phase],[visual]]), [visual])

    def test_reported_and_observed_verbs_do_not_remove_the_same_fact(self):
        a=effect('visual',{'state':'lost'},action_phase='reported')
        b=effect('visual',{'state':'lost'},action_phase='observed')
        self.assertEqual(common_effects([[a],[b]]),[a])
        b['qualifiers']['time_scope']='historical'
        self.assertEqual(common_effects([[a],[b]]),[])

    def test_shared_boat_mode_survives_different_generic_display_names(self):
        a=effect('mobility',{'mode':'boat','vehicleClass':'\u8239'},action_phase='reported')
        b=effect('mobility',{'mode':'boat','vehicleClass':'\u8239\u53ea'},action_phase='observed')
        self.assertEqual(common_effects([[a],[b]])[0]['values'],{'mode':'boat'})

    def test_same_place_uses_native_english_when_chinese_labels_differ(self):
        a=effect('location',{'place':'\u8bd1\u540dA','placeKey':'jiffirent','placeLabelEn':'JiffiRent','role':'reported'},action_phase='reported')
        b=effect('location',{'place':'\u8bd1\u540dB','placeKey':'jiffirent','placeLabelEn':'JiffiRent','role':'observed'},action_phase='observed')
        value=common_effects([[a],[b]])[0]['values']
        self.assertEqual(value['place'],'JiffiRent')
        self.assertEqual(value['role'],'reported')

    def test_english_display_capitalization_is_not_a_fact_conflict(self):
        a=effect('location',{'place':'\u52a0\u6cb9\u7ad9','placeKey':'gas station','placeLabelEn':'Gas Station','role':'passed_landmark'})
        b=effect('location',{'place':'\u52a0\u6cb9\u7ad9','placeKey':'gas station','placeLabelEn':'gas station','role':'passed_landmark'})
        self.assertEqual(common_effects([[a],[b]]),[a])

    def test_exact_weapon_condition_uses_verified_leaf_value(self):
        heavy = effect("threat", {"certainty":"confirmed","label":"\u91cd\u6b66\u88c5\u5acc\u72af"})
        record = {"effects":[],"conditional_effects":[{"when":{"slot_equals":{
            "slot":"a weapon class","values":["a heavy machine gun","an RPG"]}},"effects":[heavy]}]}
        doc = {"confirmed":{"parameters":[dict(slot_name="outer",value_en="weapon",value_basis="verified_original_grammar_expansion",
            children=[dict(slot_name="a weapon class",value_en="an RPG")])]}}
        effects, issues = materialize_effects(record,doc)
        self.assertFalse(issues)
        self.assertEqual(effects,[heavy])
        doc["confirmed"]["parameters"][0]["children"][0]["value_en"]="a pistol"
        self.assertEqual(materialize_effects(record,doc)[0],[])

    def test_composed_subject_binding_requires_real_native_parent(self):
        record = {"effects":[effect("clothing", {"subjectId":"inherit_composed_subject","parts":["top"]}, operation="clear")]}
        values, _ = materialize_effects(record,{"confirmed":{"parameters":[dict(slot_name="second suspect is",value_en="Second suspect is",value_basis="verified_original_grammar_expansion")]}})
        self.assertEqual(values[0]["values"]["subjectId"],"suspect_b")
        values, _ = materialize_effects(record,{})
        self.assertEqual(values[0]["values"]["subjectId"],"unattributed")

    def test_composite_road_vehicle_uses_actual_bicycle_leaf(self):
        params=[dict(slot_name="a road vehicle class",value_en="on a bicycle",value_basis="verified_original_grammar_expansion",children=[
            dict(slot_name="a bicycle class",value_en="a bicycle",value_zh="\u4e00\u8f86\u81ea\u884c\u8f66")])]
        record={"effects":[effect("mobility",{"mode":"vehicle","vehicleClass":{"slot":["a road vehicle class"],"transform":"vehicle_name"}})]}
        values,issues=materialize_effects(record,{"confirmed":{"parameters":params}})
        self.assertFalse(issues)
        self.assertEqual(values[0]["values"]["mode"],"bicycle")
        self.assertEqual(values[0]["values"]["vehicleClass"],"\u81ea\u884c\u8f66")
        self.assertEqual(values[0]["values"]["vehicleClassKey"],"bicycle")


class CatalogTests(unittest.TestCase):
    def catalog(self, docs):
        base = Path(os.environ.get("POLICE_METADATA_TEST_DIR", Path(__file__).resolve().parents[1]/"local/police-ui-metadata-tests"))
        base.mkdir(parents=True, exist_ok=True)
        tmp = tempfile.TemporaryDirectory(dir=base)
        self.addCleanup(tmp.cleanup)
        path = Path(tmp.name)/"catalog.sqlite"
        with closing(sqlite3.connect(path)) as db, db:
            db.executescript("pragma user_version=3; create table audio_metadata(asset_id text primary key,metadata_json text not null);")
            db.executemany("insert into audio_metadata values(?,?)", [(k,json.dumps(v)) for k,v in docs.items()])
        catalog = PoliceCatalog(path)
        self.addCleanup(catalog.close)
        return catalog

    def test_semantic_review_does_not_forge_native_association(self):
        cat = self.catalog({"a":document([effect("visual", {"state":"visual"}, source="officer")])})
        report = cat.resolve(("a",))
        self.assertTrue(report["confirmed"])
        self.assertTrue(report["semantic_review_verified"])
        self.assertFalse(report["native_association_verified"])
        self.assertEqual(report["metadata_status"], ["agent_reviewed_resource_subtitle"])

    def test_one_agent_without_independent_review_cannot_activate_metadata(self):
        cat = self.catalog({"a":document([effect("visual", {"state":"visual"})], reviewers=["author-A"])})
        report = cat.resolve(("a",))
        self.assertFalse(report["confirmed"])
        self.assertEqual(report["updates"], {})

    def test_unconfirmed_audio_never_applies_even_accepted_metadata(self):
        cat = self.catalog({"a":document([effect("visual", {"state":"visual"})])})
        result = update_from_audio_id(cat, PoliceState(), "a", confirmed=False, timestamp=1, occurrence="a")
        self.assertIsNone(result["status"])

    def test_current_public_interface_reads_reviewed_effects(self):
        cat = self.catalog({"a":document([effect("mobility", {"mode":"unknown","vehicleClass":"\u8b66\u7528\u8f66\u8f86"}, operation="replace")])})
        result = update_from_audio_id(cat, PoliceState(), "a", confirmed=True, timestamp=1, occurrence="a")
        self.assertEqual(result["status"]["mobility"]["vehicleClass"], "\u8b66\u7528\u8f66\u8f86")

    def test_aliases_with_distinct_updates_apply_only_the_shared_effect(self):
        seen = effect("visual", {"state":"visual"}, source="officer")
        cat = self.catalog({"a":document([seen,effect("wantedPhase", {"state":"pursuit"})]),
                            "b":document([seen])})
        report = cat.resolve(("a","b"))
        self.assertEqual(report["updates"]["_ui_effects"], [seen])
        self.assertFalse(report["alias_metadata_agrees"])

    def test_caption_only_still_has_an_explicit_reviewed_record(self):
        cat = self.catalog({"a":document([], relevance="caption_only")})
        report = cat.resolve(("a",))
        self.assertTrue(report["semantic_review_verified"])
        self.assertEqual(report["updates"], {"_ui_effects":[]})

    def test_complete_native_identity_reports_apply_the_reviewed_identity(self):
        for subject, name in (("jason_duval", "\u6770\u68ee·\u675c\u74e6\u5c14"), ("lucia_caminos", "\u9732\u897f\u5a05·\u5361\u7c73\u8bfa\u65af")):
            for with_priors in (False, True):
                rule = "dispatch: suspect known" + (" with priors" if with_priors else "") + " - " + subject.replace("_", " ")
                with self.subTest(rule=rule):
                    item = effect("appearance", {"subjectId":subject, "identityConfirmed":True, "name":name})
                    doc = document([])
                    doc["metadata_status"] = "verified_event"
                    doc["confirmed"]["events"] = [{"event_id":442,"native_rule_name":rule}]
                    doc["ui_annotation"].update(application_scope="composed_only", contextual_effects=[item])
                    cat = self.catalog({"a":doc})
                    report = dict(cat.resolve(("a",)), updatedAt=10, occurrence=1)
                    state = PoliceState()
                    state.apply(report)
                    snapshot = state.snapshot()
                    people = snapshot.get("appearances", []) + [snapshot.get("appearance", {})]
                    self.assertTrue(any(p.get("name") == name and p.get("identityConfirmed") for p in people))

    def test_contextual_identity_fragment_without_the_native_identity_rule_stays_inert(self):
        item = effect("appearance", {"subjectId":"jason_duval", "identityConfirmed":True, "name":"\u6770\u68ee·\u675c\u74e6\u5c14"})
        for rule in (None, "dispatch: suspect spotted in location"):
            doc = document([])
            doc["metadata_status"] = "verified_event"
            doc["confirmed"]["events"] = [{"event_id":442,"native_rule_name":rule}] if rule else []
            doc["ui_annotation"].update(application_scope="composed_only", contextual_effects=[item])
            self.assertEqual(self.catalog({"a":doc}).resolve(("a",))["updates"], {"_ui_effects":[]})

    def test_native_identity_rule_cannot_promote_a_conflicting_or_unverified_subject(self):
        for status, subject in (("agent_reviewed_resource_subtitle", "jason_duval"),
                                ("verified_event", "lucia_caminos")):
            doc = document([])
            doc["metadata_status"] = status
            doc["confirmed"]["events"] = [{"event_id":442,"native_rule_name":"dispatch: suspect known - jason duval"}]
            doc["ui_annotation"].update(application_scope="composed_only", contextual_effects=[
                effect("appearance", {"subjectId":subject, "identityConfirmed":True, "name":"\u59d3\u540d"})])
            self.assertEqual(self.catalog({"a":doc}).resolve(("a",))["updates"], {"_ui_effects":[]})


if __name__ == "__main__":
    unittest.main()
