let
  hasTag = tag: value: builtins.isAttrs value && value ? _type && value._type == tag;

  # Guards `eq`, which must return false rather than throw for operands
  # of any other kind, including untagged values.
  bothHaveTag =
    tag: a: b:
    hasTag tag a && hasTag tag b;

  isIpv4 = hasTag "ipv4";
  isIpv6 = hasTag "ipv6";
  isIp = value: isIpv4 value || isIpv6 value;

  # A value tagged `tag` holding `fields`, each forced to weak head normal
  # form in name order, so a constructor throws for a bad argument when it
  # builds the value rather than when a field is read.
  mkStrict =
    tag: fields:
    builtins.seq (builtins.foldl' (_: name: builtins.seq fields.${name} null) null (
      builtins.attrNames fields
    )) (fields // { _type = tag; });

  tryOk = value: {
    success = true;
    inherit value;
    error = null;
  };
  tryErr = error: {
    success = false;
    value = null;
    inherit error;
  };
in
{
  inherit
    bothHaveTag
    hasTag
    isIp
    isIpv4
    isIpv6
    mkStrict
    tryErr
    tryOk
    ;
}
