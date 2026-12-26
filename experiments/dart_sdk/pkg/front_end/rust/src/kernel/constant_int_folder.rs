// Port of lib/src/kernel/constant_int_folder.dart: integer constant folding
// with the VM's number semantics (`VmConstantIntFolder`) and with
// JavaScript's (`JsConstantIntFolder`).
//
// Upstream builds constants directly; here a fold gives a `Folded` value
// that the evaluator turns into a canonical constant, and an error is the
// message upstream reports (see `Abort` in constant_evaluator.rs).

use crate::kernel::constant_evaluator::Abort;

/// What a fold produces.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Folded {
    Int(i64),
    Double(f64),
    Bool(bool),
}

/// `NumberSemantics`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum NumberSemantics {
    Vm,
    Js,
}

/// Dart's `'$value'` of an int.
fn intText(value: i64) -> String {
    value.to_string()
}

/// `ConstantIntFolder._checkOperands`, for the VM (operands are ints).
fn checkOperands(op: &str, left: &str, right: f64, rightText: &str) -> Result<(), Abort> {
    if (op == "<<" || op == ">>" || op == ">>>") && right < 0.0 {
        return Err(Abort::error(
            "ConstEvalNegativeShift",
            format!("Binary operator '{op}' on '{left}' requires non-negative operand, but was '{rightText}'."),
        ));
    }
    if (op == "%" || op == "~/") && right == 0.0 {
        return Err(Abort::error("ConstEvalZeroDivisor", format!("Binary operator '{op}' on '{left}' requires non-zero divisor, but divisor was '0'.")));
    }
    Ok(())
}

/// Dart's `int %` (always non-negative).
pub fn intModulo(a: i64, b: i64) -> i64 {
    let r = a.wrapping_rem(b);
    if r < 0 {
        if b < 0 { r.wrapping_sub(b) } else { r.wrapping_add(b) }
    } else {
        r
    }
}

/// Dart's `int <<` on the VM: 64-bit, shifting out everything at 64.
fn shiftLeft(a: i64, b: i64) -> i64 {
    if b >= 64 { 0 } else { a.wrapping_shl(b as u32) }
}

/// Dart's `int >>` on the VM.
fn shiftRight(a: i64, b: i64) -> i64 {
    if b >= 64 {
        if a < 0 { -1 } else { 0 }
    } else {
        a >> b
    }
}

/// `VmConstantIntFolder.foldUnaryOperator`.
pub fn vmFoldUnaryOperator(op: &str, operand: i64) -> Result<Folded, Abort> {
    match op {
        "unary-" => Ok(Folded::Int(operand.wrapping_neg())),
        "~" => Ok(Folded::Int(!operand)),
        _ => Err(Abort::error("NotConstantExpression", format!("Unary '{op}' operation is not a constant expression."))),
    }
}

/// `VmConstantIntFolder.foldBinaryOperator`.
pub fn vmFoldBinaryOperator(op: &str, a: i64, b: i64) -> Result<Folded, Abort> {
    checkOperands(op, &intText(a), b as f64, &intText(b))?;
    Ok(match op {
        "+" => Folded::Int(a.wrapping_add(b)),
        "-" => Folded::Int(a.wrapping_sub(b)),
        "*" => Folded::Int(a.wrapping_mul(b)),
        "/" => Folded::Double(a as f64 / b as f64),
        "~/" => Folded::Int(a.wrapping_div(b)),
        "%" => Folded::Int(intModulo(a, b)),
        "|" => Folded::Int(a | b),
        "&" => Folded::Int(a & b),
        "^" => Folded::Int(a ^ b),
        "<<" => Folded::Int(shiftLeft(a, b)),
        ">>" => Folded::Int(shiftRight(a, b)),
        ">>>" => Folded::Int(if b >= 64 { 0 } else { (a >> b) & shiftLeft(1, 64 - b).wrapping_sub(1) }),
        "<" => Folded::Bool(a < b),
        "<=" => Folded::Bool(a <= b),
        ">=" => Folded::Bool(a >= b),
        ">" => Folded::Bool(a > b),
        _ => return Err(Abort::error("NotConstantExpression", format!("Binary '{op}' operation is not a constant expression."))),
    })
}

/// `VmConstantIntFolder.truncatingDivide`: `left ~/ right` where one side is
/// a double; `leftText`/`rightText` are the operands' `'$value'`.
pub fn vmTruncatingDivide(left: f64, right: f64, leftText: &str, rightText: &str) -> Result<Folded, Abort> {
    let division = left / right;
    if division.is_nan() || division.is_infinite() {
        return Err(Abort::error(
            "ConstEvalTruncateError",
            format!("Binary operator '{leftText} ~/ {rightText}' results is Infinity or NaN."),
        ));
    }
    // `double.truncate()` on the VM saturates at the int64 range.
    Ok(Folded::Int(division.trunc() as i64))
}

/// Dart's `double %` (the VM's `DartModulo`).
pub fn doubleModulo(a: f64, b: f64) -> f64 {
    let mut remainder = a % b;
    if remainder == 0.0 {
        remainder = 0.0;
    } else if remainder < 0.0 {
        if b < 0.0 {
            remainder -= b;
        } else {
            remainder += b;
        }
    }
    remainder
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn vm_ints_wrap_and_shift_like_the_vm() {
        assert_eq!(vmFoldBinaryOperator("+", i64::MAX, 1).unwrap(), Folded::Int(i64::MIN));
        assert_eq!(vmFoldBinaryOperator("<<", 1, 64).unwrap(), Folded::Int(0));
        assert_eq!(vmFoldBinaryOperator(">>", -8, 70).unwrap(), Folded::Int(-1));
        assert_eq!(vmFoldBinaryOperator(">>>", -1, 60).unwrap(), Folded::Int(15));
        assert_eq!(vmFoldBinaryOperator(">>>", -1, 0).unwrap(), Folded::Int(-1));
        assert_eq!(vmFoldBinaryOperator("%", -7, 3).unwrap(), Folded::Int(2));
        assert_eq!(vmFoldBinaryOperator("%", -7, -3).unwrap(), Folded::Int(2));
        assert_eq!(vmFoldBinaryOperator("~/", -7, 2).unwrap(), Folded::Int(-3));
        assert_eq!(vmFoldBinaryOperator("/", 1, 2).unwrap(), Folded::Double(0.5));
        assert!(vmFoldBinaryOperator("~/", 1, 0).is_err());
        assert!(vmFoldBinaryOperator("<<", 1, -1).is_err());
    }

    #[test]
    fn double_modulo_is_non_negative() {
        assert_eq!(doubleModulo(-7.5, 2.0), 0.5);
        assert_eq!(doubleModulo(-7.5, -2.0), 0.5);
        assert!(doubleModulo(-0.0, 2.0).is_sign_positive());
    }
}
