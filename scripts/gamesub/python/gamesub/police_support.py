"""Reported support states from verified native rules and original grammar text."""
import re


# Chinese unit names and labels below are escaped subtitle output data.
DISPATCH_UNITS = {
    'any available units to location': '\u8b66\u529b',
    'any available units to location - major incident': '\u8b66\u529b',
    'unit to location': '\u8b66\u529b', 'swat units to location': '\u7279\u8b66',
    'tactical units to location': '\u6218\u672f\u5355\u4f4d', 'air unit to location': '\u7a7a\u4e2d\u5355\u4f4d',
    'emt to location': '\u6025\u6551', 'fire to location': '\u6d88\u9632', 'k9 unit to location': '\u8b66\u72ac\u5355\u4f4d',
    'copy unit requests emt': '\u6025\u6551', 'response to k9 unit dispatch': '\u8b66\u72ac\u5355\u4f4d',
    'reinforcements': '\u589e\u63f4', 'requesting tactical units': '\u6218\u672f\u5355\u4f4d',
    'six star reinforcements - armed noose': '\u56fd\u5b89\u5c40',
    'six star reinforcements - coastguard': '\u6d77\u5cb8\u8b66\u536b\u961f',
    'six star reinforcements - tank': '\u5766\u514b\u652f\u63f4', 'rappeling reinforcements': '\u7ef3\u964d\u5355\u4f4d',
    'boat reinforcements': '\u6c34\u4e0a\u5355\u4f4d', 'military sending reinforcements': '\u519b\u65b9\u589e\u63f4',
    'swat units arriving': '\u7279\u8b66', 'noose units arriving': '\u56fd\u5b89\u5c40',
    'tactical units arriving': '\u6218\u672f\u5355\u4f4d', 'additional cop units arriving': '\u8b66\u529b',
    'additional reinforcements arriving': '\u589e\u63f4',
}
REQUESTS = {
    'request_aviation_search': ('\u7a7a\u4e2d\u5355\u4f4d', '\u5df2\u8bf7\u6c42\u822a\u7a7a\u641c\u7d22'),
    'request_emt': ('\u6025\u6551', '\u5df2\u8bf7\u6c42\u6025\u6551'),
    'request_emt_lowkey': ('\u6025\u6551', '\u5df2\u8bf7\u6c42\u6025\u6551'),
    'update_request_air': ('\u7a7a\u4e2d\u5355\u4f4d', '\u7a7a\u4e2d\u652f\u63f4\u8bf7\u6c42'),
    'update_request_backup': ('\u589e\u63f4', '\u5df2\u8bf7\u6c42\u589e\u63f4'),
    'update_request_swat': ('\u7279\u8b66', '\u5df2\u8bf7\u6c42\u7279\u8b66'),
    'update_request_noose_overwhelmed': ('\u56fd\u5b89\u5c40', '\u5df2\u8bf7\u6c42\u56fd\u5b89\u5c40\u652f\u63f4'),
}


def _stage(text):
    # A single native rule can contain both requests and arrival confirmations.
    # Interpret its verified original line instead of promoting the rule title.
    if re.search(r'\b(?:should|expected|expect)\b.*\b(?:soon|shortly)\b', text):
        return 'expected'
    if re.search(r'\b(?:required|needed|requested) on[ -]?scene\b', text):
        return 'requested'
    if re.search(r'\barriving\b|\bapproaching\b|\balmost (?:there|on scene)\b', text):
        return 'arriving'
    if re.search(r'\bon[ -]?scene\b|\b(?:have|has) arrived\b|\bnow here\b', text):
        return 'on_scene'
    if re.search(r'\ben[ -]?route\b|\binbound\b|\bincoming\b|\bcoming in\b|\bhead(?:ed|ing)\b|\bon the move\b|\bon (?:the|their|our) way\b|\bresponding\b', text):
        return 'en_route'
    if re.search(r'\bdispatch(?:ing|ed)?\b|\bsending\b|\bbeing (?:sent|deployed)\b|\bdeploy(?:ing|ed)\b', text):
        return 'dispatched'
    if re.search(r'\brequest(?:ing|ed)?\b|\bneed(?:ed)?\b|\brequired\b', text):
        return 'requested'
    if re.search(r'\bplease respond\b|\brespond (?:to|immediately)\b|\breport to\b', text):
        return 'ordered'
    return 'reported'


def support_update(confirmed, rules, context):
    """Return one explicit support fact, with no action-result or vehicle state."""
    short_context = context.removeprefix('dispatch_')
    if short_context.startswith('call_for_backup'):
        return dict(unit='\u589e\u63f4', stage='requested', label='\u5df2\u8bf7\u6c42\u589e\u63f4')
    if short_context in REQUESTS:
        unit, label = REQUESTS[short_context]
        return dict(unit=unit, stage='requested', label=label)
    if short_context.startswith('roadblock_set'):
        kind = {'highway': '\u516c\u8def', 'highway_ramp': '\u531d\u9053', 'intersection': '\u8def\u53e3',
                'exit': '\u51fa\u53e3', 'perpendicular': '\u6a2a\u5411', 'ahead': '\u524d\u65b9'}.get(
                    short_context.removeprefix('roadblock_set').lstrip('_'), '')
        return dict(unit='\u8def\u969c', stage='on_scene', label=kind+'\u8def\u969c\u5df2\u8bbe\u7f6e')

    native = {r.removeprefix('dispatch: ') for r in rules if r.startswith('dispatch: ')}
    text = confirmed.get('utterance_en', '').lower().replace('’', "'")
    if any(r.startswith('roadblock on street') or r == 'six star reinforcements - armed vehicle roadblocks' for r in native):
        working = bool(re.search(r'\bbeing (?:implemented|stopped|set)\b|\bare stopping\b|\bin progress\b|\bsetting up\b', text))
        return dict(unit='\u8def\u969c', stage='deploying' if working else 'ordered',
                    label='\u8def\u969c\u90e8\u7f72\u4e2d' if working else '\u8def\u969c\u90e8\u7f72\u6307\u4ee4')
    if 'air unit not available' in native:
        return dict(unit='\u7a7a\u4e2d\u5355\u4f4d', stage='unavailable', label='\u7a7a\u4e2d\u5355\u4f4d\u6682\u4e0d\u53ef\u7528')
    if 'air unit return to base' in native:
        return dict(unit='\u7a7a\u4e2d\u5355\u4f4d', stage='returning', label='\u7a7a\u4e2d\u5355\u4f4d\u8fd4\u822a')
    if 'air unit refuelling' in native or 'air unit our of fuel' in native:
        if 'return' in text or 'base' in text:
            return dict(unit='\u7a7a\u4e2d\u5355\u4f4d', stage='returning', label='\u7a7a\u4e2d\u5355\u4f4d\u8fd4\u56de\u52a0\u6cb9')
        if 'refuel' in text:
            label = '\u7a7a\u4e2d\u5355\u4f4d\u52a0\u6cb9\u4e2d' if re.search(r'currently refuel|(?:is|are) refuel', text) else '\u7a7a\u4e2d\u5355\u4f4d\u524d\u5f80\u52a0\u6cb9'
            return dict(unit='\u7a7a\u4e2d\u5355\u4f4d', stage='refueling', label=label)
        return dict(unit='\u7a7a\u4e2d\u5355\u4f4d', stage='unavailable', label='\u7a7a\u4e2d\u5355\u4f4d\u71c3\u6cb9\u4e0d\u8db3')

    units = {DISPATCH_UNITS[r] for r in native if r in DISPATCH_UNITS}
    if len(units) != 1:
        return None
    unit = next(iter(units))
    # Remove location parameters before looking for an explicit spoken unit name.
    for parameter in confirmed.get('parameters', []):
        if parameter.get('slot_name') in ('area', 'in area', 'at location', 'street'):
            text = text.replace(parameter.get('value_en', '').lower(), '<place>')
    if re.search(r'\bswat\b', text):
        unit = '\u7279\u8b66'
    elif re.search(r'\bnoose\b', text):
        unit = '\u56fd\u5b89\u5c40'
    stage = _stage(text)
    label = unit+'\u652f\u63f4\u901a\u62a5' if stage == 'reported' else ''
    if stage == 'requested' and unit == '\u589e\u63f4':
        label = '\u5df2\u8bf7\u6c42\u589e\u63f4'
    result = dict(unit=unit, stage=stage)
    if label:
        result['label'] = label
    return result
