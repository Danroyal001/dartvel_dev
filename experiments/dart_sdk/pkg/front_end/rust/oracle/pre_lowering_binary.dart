// The oracle's encoding of pre-lowering patterns (not a mirrored file; see
// ../README.md, "The pre-lowering pattern encoding").
//
// Constant evaluation is where the CFE lowers patterns, so the component it
// gets still holds them, and upstream's kernel binary format (version 141)
// cannot round-trip such a tree: `BinaryPrinter` and `BinaryBuilder`
// disagree on several pattern nodes, and some cannot be written at all.
// This library is the oracle's own, clearly separate variant of the format,
// used only for `<out>.pre.dill`: everything is format 141 byte for byte
// except the pattern nodes below, which are written the way upstream's
// *reader* expects them, plus the variable declarations upstream's format
// has no place for.
//
// Differences from upstream's BinaryPrinter (each is a point where upstream
// cannot read back what it writes):
//
//   ConstantPattern       expressionType and equalsType are written as plain
//                         DartTypes (upstream: writeOptionalNode, read with
//                         readDartType); the equals target as a non-null
//                         reference.
//   AssignedVariablePattern, IfCaseStatement, PatternAssignment,
//   PatternVariableDeclaration
//                         matchedValueType as a plain DartType (upstream:
//                         writeOptionalNode, read with readDartType).
//   RelationalPattern     expressionType and matchedValueType as plain
//                         DartTypes; the operator `Name` with writeName
//                         (upstream: writeOptionalNode(name), which throws
//                         "serialization of Names").
//   OrPattern             the joint variables are declared here, as a
//                         variable list (upstream writes references to
//                         them, but nothing declares them: the OrPattern
//                         owns them, so BinaryPrinter._getVariableIndex
//                         fails).
//   NamedPattern          recordFieldIndex + 1 (upstream writes the -1 of a
//                         field that is not a record's positional one with
//                         writeUInt30, which reads back as garbage), and
//                         checkReturn as a final byte (not written
//                         upstream; the lowering reads it).
//   PatternSwitchStatement
//                         lastCaseTerminates as a final byte (not written
//                         upstream; the lowering reads it).
//   PatternSwitchCase     its fileOffset is written first (upstream writes
//                         none, and the lowering gives it to the switch
//                         case and the block it makes).
//
// And from upstream's BinaryBuilder:
//
//   VariablePattern       its variable is pushed on the variable stack, as
//                         the printer declares it (upstream's reader does
//                         not, so a use of a pattern variable reads the
//                         wrong variable or fails).
//   OrPattern             reads the joint variables as declarations and
//                         pushes them.
//   NamedPattern, PatternSwitchStatement
//                         read those fields.
//   PatternSwitchCase     reads that fileOffset; `labelUsers` (never
//                         serialized) is rebuilt after reading: every
//                         `continue` whose target is the case.
//
// What the printer refuses (it throws rather than lose them): a scope on a
// SwitchExpressionCase, IfCaseStatement or PatternSwitchCase (or a joint
// variable scope), and the constant values constant evaluation itself fills
// in (`ConstantPattern.value`, `RelationalPattern.expressionValue`,
// `MapPatternEntry.keyValue`). `PatternSwitchCase.jointVariableFirstUseOffsets`
// is not kept (only the body builder reads it).
//
// The Rust side reads it with `kernel::binary::ast_from_binary::
// loadPreLoweringComponentFromBytes`.
import 'dart:typed_data';

import 'package:kernel/ast.dart';
import 'package:kernel/binary/ast_from_binary.dart';
import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/binary/tag.dart';

class PreLoweringBinaryPrinter extends BinaryPrinter {
  PreLoweringBinaryPrinter(Sink<List<int>> sink, {LibraryFilter? libraryFilter})
    : super(sink, libraryFilter: libraryFilter);

  void _writeVariableReference(Variable variable) {
    int? index = getVariableIndexerForTesting()?[variable];
    if (index == null) {
      throw new UnsupportedError(
        'pre-lowering encoding: reference to an undeclared variable $variable',
      );
    }
    writeUInt30(variable.binaryOffsetNoTag);
    writeUInt30(index);
  }

  Never _refuse(String what) =>
      throw new UnsupportedError('pre-lowering encoding cannot hold $what');

  @override
  void visitConstantPattern(ConstantPattern node) {
    if (node.value != null) _refuse('ConstantPattern.value');
    writeByte(Tag.ConstantPattern);
    writeOffset(node.fileOffset);
    writeNode(node.expression);
    writeDartType(node.expressionType);
    writeNonNullReference(node.equalsTargetReference);
    writeDartType(node.equalsType);
  }

  @override
  void visitAssignedVariablePattern(AssignedVariablePattern node) {
    writeByte(Tag.AssignedVariablePattern);
    writeOffset(node.fileOffset);
    writeStringReference(node.variableName);
    writeDartType(node.variableType);
    _writeVariableReference(node.writeVariable);
    writeDartType(node.matchedValueType);
    writeByte(
      (node.needsCast ? AssignedVariablePattern.FlagNeedsCast : 0) |
          (node.hasObservableEffect
              ? AssignedVariablePattern.FlagHasObservableEffect
              : 0),
    );
  }

  @override
  void visitRelationalPattern(RelationalPattern node) {
    if (node.expressionValue != null) {
      _refuse('RelationalPattern.expressionValue');
    }
    if (node.name == null) _refuse('a RelationalPattern without a name');
    writeByte(Tag.RelationalPattern);
    writeOffset(node.fileOffset);
    writeByte(node.kind.index);
    writeNode(node.expression);
    writeDartType(node.expressionType);
    writeDartType(node.matchedValueType);
    writeByte(node.accessKind.index);
    writeName(node.name!);
    writeNullAllowedReference(node.targetReference);
    if (node.typeArguments == null) {
      writeByte(Tag.Nothing);
    } else {
      writeByte(Tag.Something);
      writeNodeList(node.typeArguments!);
    }
    writeOptionalNode(node.functionType);
  }

  @override
  void visitOrPattern(OrPattern node) {
    writeByte(Tag.OrPattern);
    writeOffset(node.fileOffset);
    writeNode(node.left);
    writeNode(node.right);
    writeVariableList(node.orPatternJointVariables);
  }

  @override
  void visitNamedPattern(NamedPattern node) {
    writeByte(Tag.NamedPattern);
    writeOffset(node.fileOffset);
    writeStringReference(node.name);
    writeNode(node.pattern);
    writeName(node.fieldName);
    writeByte(node.accessKind.index);
    writeNullAllowedReference(node.targetReference);
    writeOptionalNode(node.resultType);
    writeOptionalNode(node.recordType);
    // Upstream: writeUInt30(recordFieldIndex), which is -1 unless the field
    // is a record's positional one.
    writeUInt30(node.recordFieldIndex + 1);
    if (node.typeArguments == null) {
      writeByte(Tag.Nothing);
    } else {
      writeByte(Tag.Something);
      writeNodeList(node.typeArguments!);
    }
    // Not written upstream; the lowering reads it.
    writeByte(node.checkReturn ? 1 : 0);
  }

  @override
  void visitPatternSwitchStatement(PatternSwitchStatement node) {
    super.visitPatternSwitchStatement(node);
    // Not written upstream; the lowering reads it.
    writeByte(node.lastCaseTerminates ? 1 : 0);
  }

  @override
  void visitMapPatternEntry(MapPatternEntry node) {
    if (node.keyValue != null) _refuse('MapPatternEntry.keyValue');
    super.visitMapPatternEntry(node);
  }

  @override
  void visitPatternSwitchCase(PatternSwitchCase node) {
    if (node.scope != null) _refuse('a PatternSwitchCase scope');
    if (node.jointVariableScope != null) {
      _refuse('a PatternSwitchCase joint variable scope');
    }
    // Upstream writes no fileOffset for a PatternSwitchCase; the lowering
    // gives it to the switch case and block it makes.
    writeOffset(node.fileOffset);
    writeVariableDeclarationList(node.jointVariableDeclarations);
    int length = node.patternGuards.length;
    writeUInt30(length);
    for (int i = 0; i < length; ++i) {
      writeOffset(node.caseOffsets[i]);
      writeNode(node.patternGuards[i]);
    }
    writeByte((node.isDefault ? 0x1 : 0) | (node.hasLabel ? 0x2 : 0));
    writeNode(node.body);
  }

  @override
  void visitSwitchExpressionCase(SwitchExpressionCase node) {
    if (node.scope != null) _refuse('a SwitchExpressionCase scope');
    super.visitSwitchExpressionCase(node);
  }

  @override
  void visitIfCaseStatement(IfCaseStatement node) {
    if (node.scope != null) _refuse('an IfCaseStatement scope');
    writeByte(Tag.IfCaseStatement);
    writeOffset(node.fileOffset);
    writeNode(node.expression);
    writeNode(node.patternGuard);
    writeNode(node.then);
    writeOptionalNode(node.otherwise);
    writeDartType(node.matchedValueType);
  }

  @override
  void visitPatternAssignment(PatternAssignment node) {
    writeByte(Tag.PatternAssignment);
    writeOffset(node.fileOffset);
    writeNode(node.pattern);
    writeNode(node.expression);
    writeDartType(node.matchedValueType);
  }

  @override
  void visitPatternVariableDeclaration(PatternVariableDeclaration node) {
    writeByte(Tag.PatternVariableDeclaration);
    writeOffset(node.fileOffset);
    writeNode(node.pattern);
    writeNode(node.initializer);
    writeByte(node.isFinal ? 1 : 0);
    writeDartType(node.matchedValueType);
  }
}

/// Reads what [PreLoweringBinaryPrinter] writes. Every node that can hold a
/// pattern is read here (upstream's pattern readers are private to
/// BinaryBuilder); the rest is upstream's reader.
class PreLoweringBinaryBuilder extends BinaryBuilder {
  PreLoweringBinaryBuilder(Uint8List bytes) : super(bytes);

  /// Reads the whole component and rebuilds what the format does not hold.
  void readPreLoweringComponent(Component component) {
    readComponent(component);
    component.accept(new _LabelUserCollector());
  }

  @override
  Expression readExpression() {
    switch (peekByte()) {
      case Tag.SwitchExpression:
        readByte();
        return _readSwitchExpression();
      case Tag.PatternAssignment:
        readByte();
        return _readPatternAssignment();
    }
    return super.readExpression();
  }

  @override
  Statement readStatement() {
    switch (peekByte()) {
      case Tag.IfCaseStatement:
        readByte();
        return _readIfCaseStatement();
      case Tag.PatternSwitchStatement:
        readByte();
        return _readPatternSwitchStatement();
      case Tag.PatternVariableDeclaration:
        readByte();
        return _readPatternVariableDeclaration();
    }
    return super.readStatement();
  }

  Pattern _readPattern() {
    int tag = readByte();
    switch (tag) {
      case Tag.AndPattern:
        int fileOffset = readOffset();
        return new AndPattern(_readPattern(), _readPattern())
          ..fileOffset = fileOffset;
      case Tag.AssignedVariablePattern:
        int fileOffset = readOffset();
        String variableName = readStringReference();
        DartType variableType = readDartType();
        Variable writeVariable = readVariableReference();
        DartType matchedValueType = readDartType();
        int flags = readByte();
        return AssignedVariablePattern(
          variableName: variableName,
          variableType: variableType,
          writeVariable: writeVariable,
          matchedValueType: matchedValueType,
          needsCast: flags & AssignedVariablePattern.FlagNeedsCast != 0,
          hasObservableEffect:
              flags & AssignedVariablePattern.FlagHasObservableEffect != 0,
        )..fileOffset = fileOffset;
      case Tag.CastPattern:
        int fileOffset = readOffset();
        return new CastPattern(_readPattern(), readDartType())
          ..fileOffset = fileOffset;
      case Tag.ConstantPattern:
        int fileOffset = readOffset();
        Expression expression = readExpression();
        DartType expressionType = readDartType();
        Reference equalsTargetReference = readNonNullMemberReference();
        FunctionType equalsType = readDartType() as FunctionType;
        return new ConstantPattern.byReference(
          expression: expression,
          expressionType: expressionType,
          equalsTargetReference: equalsTargetReference,
          equalsType: equalsType,
        )..fileOffset = fileOffset;
      case Tag.InvalidPattern:
        int fileOffset = readOffset();
        Expression invalidExpression = readExpression();
        List<DeclaredVariable> declaredVariables =
            readAndPushDeclaredVariableList();
        return InvalidPattern(
          invalidExpression,
          declaredVariables: declaredVariables,
        )..fileOffset = fileOffset;
      case Tag.ListPattern:
        int fileOffset = readOffset();
        DartType? typeArgument = readDartTypeOption();
        List<Pattern> patterns = _readPatternList();
        DartType requiredType = readDartType();
        DartType matchedValueType = readDartType();
        int flags = readByte();
        DartType lookupType = readDartType();
        Reference lengthTargetReference = readNonNullMemberReference();
        DartType lengthType = readDartType();
        Reference lengthCheckTargetReference = readNonNullMemberReference();
        FunctionType lengthCheckType = readDartType() as FunctionType;
        Reference sublistTargetReference = readNonNullMemberReference();
        FunctionType sublistType = readDartType() as FunctionType;
        Reference minusTargetReference = readNonNullMemberReference();
        FunctionType minusType = readDartType() as FunctionType;
        Reference indexGetTargetReference = readNonNullMemberReference();
        FunctionType indexGetType = readDartType() as FunctionType;
        return new ListPattern.byReference(
          typeArgument: typeArgument,
          patterns: patterns,
          requiredType: requiredType,
          matchedValueType: matchedValueType,
          lookupType: lookupType,
          lengthTargetReference: lengthTargetReference,
          lengthType: lengthType,
          lengthCheckTargetReference: lengthCheckTargetReference,
          lengthCheckType: lengthCheckType,
          sublistTargetReference: sublistTargetReference,
          sublistType: sublistType,
          minusTargetReference: minusTargetReference,
          minusType: minusType,
          indexGetTargetReference: indexGetTargetReference,
          indexGetType: indexGetType,
          flags: flags,
        )..fileOffset = fileOffset;
      case Tag.MapPattern:
        int fileOffset = readOffset();
        DartType? keyType = readDartTypeOption();
        DartType? valueType = readDartTypeOption();
        int length = readUInt30();
        List<MapPatternEntry> entries = [
          for (int i = 0; i < length; i++) _readMapPatternEntry(),
        ];
        DartType requiredType = readDartType();
        DartType matchedValueType = readDartType();
        int flags = readByte();
        DartType lookupType = readDartType();
        Reference containsKeyTargetReference = readNonNullMemberReference();
        FunctionType containsKeyType = readDartType() as FunctionType;
        Reference indexGetTargetReference = readNonNullMemberReference();
        FunctionType indexGetType = readDartType() as FunctionType;
        return new MapPattern.byReference(
          keyType: keyType,
          valueType: valueType,
          entries: entries,
          requiredType: requiredType,
          matchedValueType: matchedValueType,
          lookupType: lookupType,
          containsKeyTargetReference: containsKeyTargetReference,
          containsKeyType: containsKeyType,
          indexGetTargetReference: indexGetTargetReference,
          indexGetType: indexGetType,
          flags: flags,
        )..fileOffset = fileOffset;
      case Tag.NamedPattern:
        int fileOffset = readOffset();
        String name = readStringReference();
        Pattern pattern = _readPattern();
        Name fieldName = readName();
        ObjectAccessKind accessKind = ObjectAccessKind.values[readByte()];
        Reference? targetReference = readNullableMemberReference();
        DartType? resultType = readDartTypeOption();
        RecordType? recordType = readDartTypeOption() as RecordType?;
        int recordFieldIndex = readUInt30() - 1;
        DartTypeList? typeArguments;
        if (readAndCheckOptionTag()) {
          typeArguments = readDartTypeList();
        }
        bool checkReturn = readByte() == 1;
        return new NamedPattern(name, pattern)
          ..checkReturn = checkReturn
          ..fieldName = fieldName
          ..accessKind = accessKind
          ..targetReference = targetReference
          ..resultType = resultType
          ..recordType = recordType
          ..recordFieldIndex = recordFieldIndex
          ..typeArguments = typeArguments
          ..fileOffset = fileOffset;
      case Tag.NullAssertPattern:
        int fileOffset = readOffset();
        return new NullAssertPattern(_readPattern())..fileOffset = fileOffset;
      case Tag.NullCheckPattern:
        int fileOffset = readOffset();
        return new NullCheckPattern(_readPattern())..fileOffset = fileOffset;
      case Tag.ObjectPattern:
        int fileOffset = readOffset();
        DartType requiredType = readDartType();
        List<NamedPattern> fields = [
          for (int i = 0, length = readUInt30(); i < length; i++)
            _readPattern() as NamedPattern,
        ];
        DartType matchedValueType = readDartType();
        bool needsCheck = readByte() == 1;
        return new ObjectPattern(
          requiredType: requiredType,
          fields: fields,
          matchedValueType: matchedValueType,
          needsCheck: needsCheck,
        )..fileOffset = fileOffset;
      case Tag.OrPattern:
        int fileOffset = readOffset();
        Pattern left = _readPattern();
        Pattern right = _readPattern();
        List<DeclaredVariable> orPatternJointVariables =
            readAndPushDeclaredVariableList();
        return new OrPattern(
          left,
          right,
          orPatternJointVariables: orPatternJointVariables,
        )..fileOffset = fileOffset;
      case Tag.RecordPattern:
        int fileOffset = readOffset();
        List<Pattern> patterns = _readPatternList();
        RecordType requiredType = readDartType() as RecordType;
        DartType matchedValueType = readDartType();
        bool needsCheck = readByte() == 1;
        RecordType lookupType = readDartType() as RecordType;
        return new RecordPattern(
          patterns: patterns,
          requiredType: requiredType,
          matchedValueType: matchedValueType,
          needsCheck: needsCheck,
          lookupType: lookupType,
        )..fileOffset = fileOffset;
      case Tag.RelationalPattern:
        int fileOffset = readOffset();
        RelationalPatternKind kind = RelationalPatternKind.values[readByte()];
        Expression expression = readExpression();
        DartType expressionType = readDartType();
        DartType matchedValueType = readDartType();
        RelationalAccessKind accessKind =
            RelationalAccessKind.values[readByte()];
        Name name = readName();
        Reference? targetReference = readNullableMemberReference();
        DartTypeList? typeArguments;
        if (readAndCheckOptionTag()) {
          typeArguments = readDartTypeList();
        }
        FunctionType? functionType = readDartTypeOption() as FunctionType?;
        return new RelationalPattern.byReference(
          kind: kind,
          expression: expression,
          expressionType: expressionType,
          matchedValueType: matchedValueType,
          accessKind: accessKind,
          name: name,
          targetReference: targetReference,
          typeArguments: typeArguments,
          functionType: functionType,
        )..fileOffset = fileOffset;
      case Tag.RestPattern:
        int fileOffset = readOffset();
        Pattern? subPattern = readAndCheckOptionTag() ? _readPattern() : null;
        return new RestPattern(subPattern)..fileOffset = fileOffset;
      case Tag.VariablePattern:
        int fileOffset = readOffset();
        DartType? type = readDartTypeOption();
        DeclaredVariable variable = readDeclaredVariable();
        // The printer declared it (BinaryPrinter.writeVariable).
        variableStack.add(variable);
        DartType matchedValueType = readDartType();
        return new VariablePattern(
          type: type,
          variable: variable,
          matchedValueType: matchedValueType,
        )..fileOffset = fileOffset;
      case Tag.WildcardPattern:
        int fileOffset = readOffset();
        return new WildcardPattern(readDartTypeOption())
          ..fileOffset = fileOffset;
      default:
        throw fail('unexpected pattern tag: $tag');
    }
  }

  List<Pattern> _readPatternList() => [
    for (int i = 0, length = readUInt30(); i < length; i++) _readPattern(),
  ];

  MapPatternEntry _readMapPatternEntry() {
    int tag = readByte();
    switch (tag) {
      case Tag.MapPatternEntry:
        int fileOffset = readOffset();
        Expression key = readExpression();
        Pattern value = _readPattern();
        DartType? keyType = readDartTypeOption();
        return new MapPatternEntry(key, value)
          ..keyType = keyType
          ..fileOffset = fileOffset;
      case Tag.MapPatternRestEntry:
        int fileOffset = readOffset();
        return new MapPatternRestEntry()..fileOffset = fileOffset;
      default:
        throw fail('unexpected pattern tag: $tag');
    }
  }

  PatternGuard _readPatternGuard() {
    int fileOffset = readOffset();
    Pattern pattern = _readPattern();
    Expression? guard = readExpressionOption();
    return new PatternGuard(pattern, guard)..fileOffset = fileOffset;
  }

  SwitchExpression _readSwitchExpression() {
    int fileOffset = readOffset();
    Expression expression = readExpression();
    DartType? expressionType = readDartTypeOption();
    List<SwitchExpressionCase> cases = [
      for (int i = 0, length = readUInt30(); i < length; i++)
        _readSwitchExpressionCase(),
    ];
    DartType? staticType = readDartTypeOption();
    return new SwitchExpression(expression, cases)
      ..expressionType = expressionType
      ..staticType = staticType
      ..fileOffset = fileOffset;
  }

  SwitchExpressionCase _readSwitchExpressionCase() {
    int fileOffset = readOffset();
    PatternGuard patternGuard = _readPatternGuard();
    Expression expression = readExpression();
    return new SwitchExpressionCase(patternGuard, expression)
      ..fileOffset = fileOffset;
  }

  IfCaseStatement _readIfCaseStatement() {
    int fileOffset = readOffset();
    Expression expression = readExpression();
    PatternGuard patternGuard = _readPatternGuard();
    Statement then = readStatement();
    Statement? otherwise = readStatementOption();
    DartType matchedValueType = readDartType();
    return new IfCaseStatement(
      expression: expression,
      patternGuard: patternGuard,
      then: then,
      otherwise: otherwise,
      matchedValueType: matchedValueType,
    )..fileOffset = fileOffset;
  }

  PatternAssignment _readPatternAssignment() {
    int fileOffset = readOffset();
    Pattern pattern = _readPattern();
    Expression expression = readExpression();
    DartType matchedValueType = readDartType();
    return new PatternAssignment(
      pattern: pattern,
      expression: expression,
      matchedValueType: matchedValueType,
    )..fileOffset = fileOffset;
  }

  PatternVariableDeclaration _readPatternVariableDeclaration() {
    int fileOffset = readOffset();
    Pattern pattern = _readPattern();
    Expression expression = readExpression();
    bool isFinal = readByte() == 1;
    DartType matchedValueType = readDartType();
    return new PatternVariableDeclaration(
      pattern,
      expression,
      isFinal: isFinal,
      matchedValueType: matchedValueType,
    )..fileOffset = fileOffset;
  }

  PatternSwitchStatement _readPatternSwitchStatement() {
    int fileOffset = readOffset();
    Expression expression = readExpression();
    DartType? expressionType = readDartTypeOption();
    int count = readUInt30();
    List<PatternSwitchCase> cases = [
      for (int i = 0; i < count; i++)
        new PatternSwitchCase(
          [],
          [],
          dummyStatement,
          isDefault: false,
          hasLabel: false,
          jointVariableDeclarations: [],
          jointVariableFirstUseOffsets: null,
          jointVariableScope: null,
        ),
    ];
    switchCaseStack.addAll(cases);
    for (PatternSwitchCase caseNode in cases) {
      caseNode.fileOffset = readOffset();
      int variableCount = readUInt30();
      for (int i = 0; i < variableCount; ++i) {
        caseNode.jointVariableDeclarations.add(
          readVariableDeclaration()..parent = caseNode,
        );
      }
      int caseCount = readUInt30();
      for (int i = 0; i < caseCount; ++i) {
        caseNode.caseOffsets.add(readOffset());
        caseNode.patternGuards.add(_readPatternGuard()..parent = caseNode);
      }
      int flags = readByte();
      caseNode.isDefault = (flags & 0x1) != 0;
      caseNode.hasLabel = (flags & 0x2) != 0;
      caseNode.body = readStatement()..parent = caseNode;
    }
    switchCaseStack.length -= count;
    return new PatternSwitchStatement(expression, cases)
      ..lastCaseTerminates = readByte() == 1
      ..expressionTypeInternal = expressionType
      ..fileOffset = fileOffset;
  }
}

/// Rebuilds `PatternSwitchCase.labelUsers`, which the format does not hold.
class _LabelUserCollector extends RecursiveVisitor {
  @override
  void visitContinueSwitchStatement(ContinueSwitchStatement node) {
    SwitchCase target = node.target;
    if (target is PatternSwitchCase) target.labelUsers.add(node);
    super.visitContinueSwitchStatement(node);
  }
}
