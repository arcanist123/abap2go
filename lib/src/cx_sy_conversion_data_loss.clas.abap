CLASS cx_sy_conversion_data_loss DEFINITION PUBLIC INHERITING FROM cx_sy_conversion_error CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_conversion_data_loss IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `A conversion would lose data.`.
  ENDMETHOD.
ENDCLASS.
