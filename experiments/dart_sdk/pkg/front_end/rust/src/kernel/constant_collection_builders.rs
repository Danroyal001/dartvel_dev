// Port of lib/src/kernel/constant_collection_builders.dart (a part of
// constant_evaluator.dart): `ListConstantBuilder`, `SetConstantBuilder` and
// `MapConstantBuilder`, for fully evaluated collections (the VM backend
// does not lower collection constants, and an unevaluated element makes the
// evaluator decline before it gets here).

use std::collections::HashSet;

use kernel::ast::*;

use crate::kernel::constant_evaluator::{Abort, ConstantEvaluator};

type R<T> = Result<T, Abort>;

impl<'a> ConstantEvaluator<'a> {
    /// The entries of a spread (`addSpread`'s fully evaluated case).
    fn spreadEntries(&mut self, spreadExpression: &Expression, map: bool) -> R<Vec<(ConstId, Option<ConstId>)>> {
        let spread = self.evaluate(spreadExpression)?;
        match self.constants.get(spread) {
            Constant::Null => Err(Abort::error("ConstEvalNullValue", "Null value during constant evaluation.")),
            Constant::List { entries, .. } | Constant::Set { entries, .. } if !map => Ok(entries.iter().map(|e| (*e, None)).collect()),
            Constant::Map { entries, .. } if map => Ok(entries.iter().map(|(k, v)| (*k, Some(*v))).collect()),
            _ if map => Err(Abort::error("ConstEvalNotMapInSpread", "Only maps can be spread into a constant map.")),
            _ => Err(Abort::error("ConstEvalNotListOrSetInSpread", "Only lists and sets can be spread into a constant list or set.")),
        }
    }

    /// `ListConstantBuilder.addConstant`.
    fn addListElement(&mut self, entries: &mut Vec<ConstId>, constant: ConstId, elementType: &DartType) -> R<()> {
        let value = self.ensureElementType(constant, elementType)?;
        entries.push(value);
        Ok(())
    }

    fn ensureElementType(&mut self, constant: ConstId, t: &DartType) -> R<ConstId> {
        // `ensureIsSubtype`, through the evaluator's subtype test.
        let constantType = self.constantType(constant)?;
        let isRecord = matches!(self.constants.get(constant), Constant::Record { .. });
        if isRecord {
            return Err(Abort::unported("a record element of a constant collection"));
        }
        match self.types.isSubtypeOf(&constantType, t) {
            Some(true) => Ok(constant),
            Some(false) => Err(Abort::error("ConstEvalInvalidType", "The element does not have the collection's element type.")),
            None => Err(Abort::unported("a subtype test the type-system port has not reached")),
        }
    }

    /// `SetConstantBuilder.addConstant`.
    fn addSetElement(&mut self, entries: &mut Vec<ConstId>, seen: &mut HashSet<ConstId>, constant: ConstId, elementType: &DartType) -> R<()> {
        if !self.hasPrimitiveEqual(constant)? {
            return Err(Abort::error("ConstEvalElementNotPrimitiveEquality", "The element of a constant set does not have primitive equality."));
        }
        if !seen.insert(constant) {
            return Err(Abort::error("ConstEvalDuplicateElement", "The element is already in the constant set."));
        }
        let value = self.ensureElementType(constant, elementType)?;
        entries.push(value);
        Ok(())
    }

    /// `MapConstantBuilder.addConstant`.
    fn addMapEntry(
        &mut self,
        entries: &mut Vec<(ConstId, ConstId)>,
        seen: &mut HashSet<ConstId>,
        key: ConstId,
        value: ConstId,
        keyType: &DartType,
        valueType: &DartType,
    ) -> R<()> {
        if !self.hasPrimitiveEqual(key)? {
            return Err(Abort::error("ConstEvalKeyNotPrimitiveEquality", "The key of a constant map does not have primitive equality."));
        }
        if !seen.insert(key) {
            return Err(Abort::error("ConstEvalDuplicateKey", "The key is already in the constant map."));
        }
        let key = self.ensureElementType(key, keyType)?;
        let value = self.ensureElementType(value, valueType)?;
        entries.push((key, value));
        Ok(())
    }

    pub(crate) fn buildList(&mut self, elementType: DartType, expressions: &[Expression]) -> R<ConstId> {
        let mut entries = Vec::with_capacity(expressions.len());
        for element in expressions {
            let constant = self.evaluate(element)?;
            self.addListElement(&mut entries, constant, &elementType)?;
        }
        self.constants.canonicalize(Constant::List { typeArgument: elementType, entries })
    }

    pub(crate) fn buildListConcatenation(&mut self, elementType: DartType, lists: &[Expression]) -> R<ConstId> {
        let mut entries = Vec::new();
        for list in lists {
            for (entry, _) in self.spreadEntries(list, false)? {
                self.addListElement(&mut entries, entry, &elementType)?;
            }
        }
        self.constants.canonicalize(Constant::List { typeArgument: elementType, entries })
    }

    pub(crate) fn buildSet(&mut self, elementType: DartType, expressions: &[Expression]) -> R<ConstId> {
        let mut entries = Vec::with_capacity(expressions.len());
        let mut seen = HashSet::new();
        for element in expressions {
            let constant = self.evaluate(element)?;
            self.addSetElement(&mut entries, &mut seen, constant, &elementType)?;
        }
        self.constants.canonicalize(Constant::Set { typeArgument: elementType, entries })
    }

    pub(crate) fn buildSetConcatenation(&mut self, elementType: DartType, sets: &[Expression]) -> R<ConstId> {
        let mut entries = Vec::new();
        let mut seen = HashSet::new();
        for set in sets {
            for (entry, _) in self.spreadEntries(set, false)? {
                self.addSetElement(&mut entries, &mut seen, entry, &elementType)?;
            }
        }
        self.constants.canonicalize(Constant::Set { typeArgument: elementType, entries })
    }

    pub(crate) fn buildMap(&mut self, keyType: DartType, valueType: DartType, elements: &[MapLiteralEntry]) -> R<ConstId> {
        let mut entries = Vec::with_capacity(elements.len());
        let mut seen = HashSet::new();
        for element in elements {
            let key = self.evaluate(&element.key)?;
            let value = self.evaluate(&element.value)?;
            self.addMapEntry(&mut entries, &mut seen, key, value, &keyType, &valueType)?;
        }
        self.constants.canonicalize(Constant::Map { keyType, valueType, entries })
    }

    pub(crate) fn buildMapConcatenation(&mut self, keyType: DartType, valueType: DartType, maps: &[Expression]) -> R<ConstId> {
        let mut entries = Vec::new();
        let mut seen = HashSet::new();
        for map in maps {
            for (key, value) in self.spreadEntries(map, true)? {
                self.addMapEntry(&mut entries, &mut seen, key, value.unwrap(), &keyType, &valueType)?;
            }
        }
        self.constants.canonicalize(Constant::Map { keyType, valueType, entries })
    }
}
