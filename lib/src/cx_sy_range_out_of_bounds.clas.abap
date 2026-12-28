CLASS cx_sy_range_out_of_bounds DEFINITION PUBLIC INHERITING FROM cx_sy_data_access_error CREATE PUBLIC.
  PUBLIC SECTION.
    DATA offset TYPE i READ-ONLY.
    DATA length TYPE i READ-ONLY.
    DATA size TYPE i READ-ONLY.
    METHODS if_message~get_text REDEFINITION.
ENDCLASS.

CLASS cx_sy_range_out_of_bounds IMPLEMENTATION.
  METHOD if_message~get_text.
    result = `An offset or a length lies outside the data object.`.
  ENDMETHOD.
ENDCLASS.
